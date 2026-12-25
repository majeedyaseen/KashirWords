@testable import App
import Foundation
import SQLKit
import Testing
import Vapor

extension DatabaseTests {
    @Suite("Permissions")
    struct PermissionTests {
        static let everyone: Set<Role> = [.contentEditor, .publisher, .superAdmin]
        static let reviewers: Set<Role> = [.publisher, .superAdmin]
        static let id = "00000000-0000-4000-8000-000000000000"

        /// The role matrix of docs/API_CONTRACT.md §3, per route.
        static let matrix: [(HTTPMethod, String, Set<Role>)] = [
            (.GET, "admin/users", [.superAdmin]), (.POST, "admin/users", [.superAdmin]), (.PATCH, "admin/users/:id", [.superAdmin]),
            (.GET, "admin/words", everyone), (.POST, "admin/words", everyone), (.GET, "admin/words/duplicates", everyone),
            (.GET, "admin/words/:id", everyone), (.PATCH, "admin/words/:id", everyone),
            (.GET, "admin/categories", everyone), (.POST, "admin/categories", everyone), (.POST, "admin/categories/reorder", everyone),
            (.GET, "admin/categories/:id", everyone), (.PATCH, "admin/categories/:id", everyone),
            (.GET, "admin/lessons", everyone), (.POST, "admin/lessons", everyone), (.GET, "admin/lessons/:id", everyone), (.PATCH, "admin/lessons/:id", everyone),
            (.GET, "admin/learning-paths", everyone), (.POST, "admin/learning-paths", everyone),
            (.GET, "admin/learning-paths/:id", everyone), (.PUT, "admin/learning-paths/:id", everyone),
            (.GET, "admin/assets", everyone), (.GET, "admin/assets/:id", everyone), (.PATCH, "admin/assets/:id", everyone),
            (.POST, "admin/assets/upload-intents", everyone), (.POST, "admin/assets/:id/complete", everyone),
            (.POST, "admin/content/validate", everyone), (.GET, "admin/content/publications", everyone),
            (.POST, "admin/content/publish", reviewers), (.POST, "admin/content/publications/:version/rollback", reviewers),
            (.GET, "admin/audit-log", reviewers), (.GET, "admin/dashboard", everyone),
        ]

        @Test("Every admin route: 401 without a session, 403 for roles without the permission")
        func roleMatrix() async throws {
            try await API.run { api async throws in
                // A new admin route must be added to the matrix, or this fails.
                let registered = Set(api.app.routes.all.filter { $0.path.map(\.description).starts(with: ["v1", "admin"]) }
                    .map { "\($0.method) \($0.path.dropFirst().map(\.description).joined(separator: "/"))" })
                #expect(registered == Set(Self.matrix.map { "\($0.0) \($0.1)" }))

                var clients: [Role: API] = [:]
                for role in Role.allCases { clients[role] = try await api.signedIn(role) }
                for (method, route, allowed) in Self.matrix {
                    let path = route.replacingOccurrences(of: ":id", with: Self.id)
                    try await api.send(method, path, expect: .unauthorized)
                    for role in Role.allCases {
                        let status = try await api.app.testing().sendRequest(method, "v1/\(path)", headers: ["Authorization": "Bearer \(clients[role]!.token!)"]).status
                        if allowed.contains(role) {
                            #expect(status != .forbidden && status != .unauthorized && status.code < 500, "\(role) \(method) \(route): \(status)")
                        } else {
                            #expect(status == .forbidden, "\(role) \(method) \(route): \(status)")
                        }
                    }
                }
            }
        }

        @Test("Services refuse an actor without the permission even if a route forgot to")
        func serviceChecks() async throws {
            try await API.run { api async throws in
                let nobody = ChangeContext(actor: .user(AdminPrincipal(id: .random(), email: "x@example.test", roles: [], sessionID: .random())))
                let users = UserService(database: api.app.db, hasher: api.app.passwordHasher, context: nobody)
                let categories = CategoryService(database: api.app.db, context: nobody)
                await #expect(throws: APIError.self) { _ = try await categories.create(CategoryInput(title: "X", sortOrder: 0)) }
                await #expect(throws: APIError.self) {
                    _ = try await users.create(.init(email: "a@b.test", displayName: "A", roles: [.superAdmin], initialPassword: API.password))
                }
                let stored = try await api.count("SELECT count(*) FROM categories")
                #expect(stored == 0)
            }
        }

        @Test("Role changes and deactivation take effect on the next request")
        func immediateEffect() async throws {
            try await API.run { api async throws in
                let root = try await api.signedIn(.superAdmin)
                let user = try await api.createUser("p@example.test", [.publisher])
                let publisher = api.with(token: try await api.login("p@example.test").json["accessToken"] as? String)
                try await publisher.send(.GET, "admin/audit-log", schema: "AuditPage")

                let update: [String: Any] = ["displayName": "P", "roles": ["contentEditor"], "isActive": true]
                try await root.send(.PATCH, "admin/users/\(user.id)", update, schema: "AdminUser", ifMatch: "\"1\"")
                try await publisher.send(.GET, "admin/audit-log", expect: .forbidden)
                try await root.send(.PATCH, "admin/users/\(user.id)", update.setting("isActive", false), schema: "AdminUser", ifMatch: "\"2\"")
                try await publisher.send(.GET, "auth/me", expect: .unauthorized)
                #expect(try await api.count("SELECT count(*) FROM refresh_tokens WHERE revoked_reason = 'userDeactivated'") == 1)
            }
        }
    }

    @Suite("Admin users")
    struct UserTests {
        @Test("Create, list and update; duplicate emails and invalid input are refused")
        func lifecycle() async throws {
            try await API.run { api async throws in
                let root = try await api.signedIn(.superAdmin)
                let input: [String: Any] = ["email": "new@example.test", "displayName": " New ", "roles": ["publisher", "contentEditor"], "initialPassword": API.password]
                let created = try await root.send(.POST, "admin/users", input, schema: "AdminUser", expect: .created)
                #expect(created.json["displayName"] as? String == "New")
                _ = try await api.login("new@example.test")
                try await root.send(.POST, "admin/users", input.setting("email", "NEW@example.test"), expect: .conflict)
                let invalid: [String: Any] = ["email": "nope", "displayName": "", "roles": [String](), "initialPassword": "short"]
                #expect(try await root.send(.POST, "admin/users", invalid, expect: .unprocessableEntity).issues
                    == ["email": "invalid_value", "displayName": "required", "roles": "required", "initialPassword": "too_short"])
                #expect(try await root.send(.POST, "admin/users", input.setting("roles", ["owner"]), expect: .unprocessableEntity).issues == ["roles[0]": "invalid_value"])

                let first = try await root.send(.GET, "admin/users?limit=1", schema: "AdminUserPage")
                let cursor = try #require(first.json["nextCursor"] as? String)
                let second = try await root.send(.GET, "admin/users?limit=1&cursor=\(cursor)", schema: "AdminUserPage")
                #expect(second.json["nextCursor"] is NSNull)
                #expect(Set((first.items + second.items).compactMap { $0["email"] as? String }).count == 2)
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE before::text ILIKE '%password%' OR after::text ILIKE '%password%'") == 0)
            }
        }

        @Test("The last active super admin cannot be demoted or deactivated")
        func lastSuperAdmin() async throws {
            try await API.run { api async throws in
                let root = try await api.signedIn(.superAdmin)
                let id = try await root.send(.GET, "auth/me", schema: "AdminUser").id
                let update: [String: Any] = ["displayName": "Root", "roles": ["superAdmin"], "isActive": true]
                #expect(try await root.send(.PATCH, "admin/users/\(id)", update.setting("isActive", false), ifMatch: "\"1\"", expect: .conflict).code == "conflict")
                try await root.send(.PATCH, "admin/users/\(id)", update.setting("roles", ["publisher"]), ifMatch: "\"1\"", expect: .conflict)
                _ = try await api.createUser("second@example.test", [.superAdmin])
                try await root.send(.PATCH, "admin/users/\(id)", update.setting("roles", ["publisher"]), schema: "AdminUser", ifMatch: "\"1\"")
            }
        }
    }
}
