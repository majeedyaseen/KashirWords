import Fluent
import SQLKit
import Vapor

/// Contract `AdminUser`. Never carries the password hash.
struct AdminUser: Codable, Sendable, Revisioned {
    var id: EntityID
    var email: String
    var displayName: String
    var roles: [Role]
    var isActive: Bool
    @ExplicitNull var lastLoginAt: Date?
    var revision: Int
}

struct UserRepository {
    let sql: any SQLDatabase

    static let document: SQLQueryString = """
        jsonb_build_object(
            'id', users.id, 'email', users.email, 'displayName', users.display_name,
            'roles', (SELECT coalesce(jsonb_agg(r.key ORDER BY r.key), '[]') FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = users.id),
            'isActive', users.is_active, 'lastLoginAt', \(unsafeRaw: SQLText.timestamp("users.last_login_at")), 'revision', users.revision)
        """

    func find(_ id: EntityID) async throws -> AdminUser? {
        try await sql.documents(AdminUser.self, "SELECT (\(Self.document))::text AS doc FROM users WHERE id = \(bind: id.uuid)").first
    }

    func page(_ page: PageRequest) async throws -> Page<AdminUser> {
        try await sql.page(AdminUser.self, page, orderedBy: "created_at", from: "users", where: "TRUE", document: Self.document)
    }
}

/// Creates and changes admin users. `create-admin` and `/admin/users` both go through here.
struct UserService {
    let database: any Database
    let hasher: PasswordHasher
    let context: ChangeContext

    struct Creation: Decodable, Sendable {
        var email: String
        var displayName: String
        var roles: [Role]
        var initialPassword: String
    }

    struct Update: Decodable, Sendable {
        var displayName: String
        var roles: [Role]
        var isActive: Bool
    }

    func create(_ input: Creation) async throws -> AdminUser {
        try context.actor.require(.manageUsers)
        var validator = Validator()
        let email = validator.text(input.email, "email", min: 3, max: 254)
        if email.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) == nil {
            validator.fail("email", "invalid_value", "Must be an email address")
        }
        let name = validator.text(input.displayName, "displayName", max: 120)
        Self.validate(roles: input.roles, &validator)
        PasswordHasher.validate(input.initialPassword, field: "initialPassword", &validator)
        try validator.throwIfInvalid()

        let hash = try await hasher.hash(input.initialPassword)
        return try await database.transaction { database in
            let sql = database.sql
            guard try await !sql.exists("FROM users WHERE lower(email) = lower(\(bind: email))") else {
                throw APIError.conflict("A user with this email already exists")
            }
            let id = EntityID.random()
            try await sql.raw("INSERT INTO users (id, email, display_name, password_hash) VALUES (\(bind: id.uuid), \(bind: email), \(bind: name), \(bind: hash))").run()
            try await setRoles(input.roles, userID: id, sql)
            let user = try await require(id, sql)
            try await AuditLog(sql: sql).record("user.created", .user, id: id, after: user, context: context)
            return user
        }
    }

    func update(_ id: EntityID, revision: Int, _ input: Update) async throws -> AdminUser {
        try context.actor.require(.manageUsers)
        var validator = Validator()
        let name = validator.text(input.displayName, "displayName", max: 120)
        Self.validate(roles: input.roles, &validator)
        try validator.throwIfInvalid()

        return try await database.transaction { database in
            let sql = database.sql
            // One user change at a time, so two super admins cannot remove each other concurrently.
            try await sql.raw("LOCK TABLE user_roles IN SHARE ROW EXCLUSIVE MODE").run()
            let before = try await require(id, sql)
            guard before.revision == revision else { throw APIError.preconditionFailed() }

            try await sql.raw("""
                UPDATE users SET display_name = \(bind: name), is_active = \(bind: input.isActive), revision = revision + 1 WHERE id = \(bind: id.uuid)
                """).run()
            try await setRoles(input.roles, userID: id, sql)
            guard try await sql.exists("""
                FROM users u JOIN user_roles ur ON ur.user_id = u.id JOIN roles r ON r.id = ur.role_id WHERE r.key = 'superAdmin' AND u.is_active
                """) else {
                throw APIError.conflict("At least one active super admin must remain")
            }
            if before.isActive, !input.isActive {
                try await AuthRepository(sql: sql).revokeAll(userID: id, .userDeactivated)
            }
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("user.updated", .user, id: id, before: before, after: after, context: context)
            return after
        }
    }

    private static func validate(roles: [Role], _ validator: inout Validator) {
        if roles.isEmpty { validator.fail("roles", "required", "Choose at least one role") }
        validator.unique(roles, "roles", "This role is listed twice")
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> AdminUser {
        guard let user = try await UserRepository(sql: sql).find(id) else { throw APIError.notFound() }
        return user
    }

    private func setRoles(_ roles: [Role], userID: EntityID, _ sql: any SQLDatabase) async throws {
        let keys = try CanonicalJSON.string(roles)
        try await sql.raw("""
            DELETE FROM user_roles WHERE user_id = \(bind: userID.uuid)
              AND role_id NOT IN (SELECT id FROM roles WHERE key IN (SELECT jsonb_array_elements_text(\(bind: keys)::jsonb)))
            """).run()
        try await sql.raw("""
            INSERT INTO user_roles (user_id, role_id, granted_by)
            SELECT \(bind: userID.uuid), id, \(bind: context.actor.userID?.uuid) FROM roles WHERE key IN (SELECT jsonb_array_elements_text(\(bind: keys)::jsonb))
            ON CONFLICT DO NOTHING
            """).run()
    }
}

struct UserController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let users = routes.requiring(.manageUsers).grouped("users")
        users.get { request async throws in
            try Response.json(try await UserRepository(sql: request.db.sql).page(PageRequest(request)))
        }
        users.post { request async throws in
            try Response.json(try await service(request).create(request.jsonBody(UserService.Creation.self)), status: .created)
        }
        users.patch(":id") { request async throws in
            let id = try request.entityID(), revision = try request.ifMatchRevision()
            return try Response.json(try await service(request).update(id, revision: revision, request.jsonBody(UserService.Update.self)))
        }
    }

    private func service(_ request: Request) throws -> UserService {
        UserService(database: request.db, hasher: request.application.passwordHasher, context: try request.changeContext)
    }
}
