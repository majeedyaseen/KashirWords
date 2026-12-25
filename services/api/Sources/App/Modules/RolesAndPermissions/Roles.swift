/// Contract `Role`.
enum Role: String, Codable, CaseIterable, Sendable {
    case superAdmin, contentEditor, publisher
}

/// One row of the role matrix in docs/API_CONTRACT.md §3.
enum Permission: CaseIterable, Sendable {
    case readContent, editContent, verifyWrittenForms, manageAssets, validateContent, publish, readAuditLog, manageUsers
}

extension Role {
    var permissions: Set<Permission> {
        switch self {
        case .superAdmin: Set(Permission.allCases)
        case .contentEditor: [.readContent, .editContent, .manageAssets, .validateContent]
        case .publisher: [.readContent, .editContent, .verifyWrittenForms, .manageAssets, .validateContent, .publish, .readAuditLog]
        }
    }
}

/// Who is making a change: a signed-in admin, or a command run by an operator.
enum Actor: Sendable {
    case user(AdminPrincipal)
    case command

    func can(_ permission: Permission) -> Bool {
        switch self {
        case .user(let principal): principal.roles.contains { $0.permissions.contains(permission) }
        case .command: true
        }
    }

    /// Services call this even though routes are already guarded (defence in depth).
    func require(_ permission: Permission) throws {
        guard can(permission) else { throw APIError.forbidden() }
    }

    var userID: EntityID? {
        if case .user(let principal) = self { return principal.id }
        return nil
    }
}

/// The authenticated admin of a request, loaded from the database on every request.
struct AdminPrincipal: Sendable {
    var id: EntityID
    var email: String
    var roles: Set<Role>
    var sessionID: EntityID
}

/// A change's author plus the request it came from, for the audit log.
struct ChangeContext: Sendable {
    var actor: Actor
    var requestID: String?
}
