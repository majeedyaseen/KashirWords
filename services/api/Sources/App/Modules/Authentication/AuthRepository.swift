import SQLKit
import Vapor

/// Sessions: a session is a family of refresh tokens, of which at most one is usable.
struct AuthRepository {
    let sql: any SQLDatabase

    enum RevocationReason: String { case rotated, reused, logout, passwordChanged, userDeactivated, admin }

    struct Credentials { var id: EntityID; var passwordHash: String }

    func activeCredentials(email: String) async throws -> Credentials? {
        guard let row = try await sql.raw("SELECT id, password_hash FROM users WHERE lower(email) = lower(\(bind: email)) AND is_active").first() else { return nil }
        return Credentials(id: EntityID(try row.decode(column: "id", as: UUID.self)), passwordHash: try row.decode(column: "password_hash", as: String.self))
    }

    func passwordHash(userID: EntityID) async throws -> String? {
        try await sql.raw("SELECT password_hash FROM users WHERE id = \(bind: userID.uuid)").first()?.decode(column: "password_hash", as: String.self)
    }

    func roles(userID: EntityID) async throws -> Set<Role> {
        let rows = try await sql.raw("SELECT r.key FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = \(bind: userID.uuid)").all()
        return Set(try rows.compactMap { Role(rawValue: try $0.decode(column: "key", as: String.self)) })
    }

    /// The user behind an access token, if still active and the session is not revoked.
    func principal(userID: EntityID, sessionID: EntityID) async throws -> AdminPrincipal? {
        guard let row = try await sql.raw("""
            SELECT u.email, coalesce((SELECT string_agg(r.key, ',') FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = u.id), '') AS roles
            FROM users u
            WHERE u.id = \(bind: userID.uuid) AND u.is_active
              AND EXISTS (SELECT 1 FROM refresh_tokens t WHERE t.family_id = \(bind: sessionID.uuid) AND t.user_id = u.id AND t.revoked_at IS NULL)
            """).first() else { return nil }
        let roles = try row.decode(column: "roles", as: String.self).split(separator: ",").compactMap { Role(rawValue: String($0)) }
        return AdminPrincipal(id: userID, email: try row.decode(column: "email", as: String.self), roles: Set(roles), sessionID: sessionID)
    }

    struct StoredToken { var id: UUID; var familyID: EntityID; var userID: EntityID?; var isExpired: Bool; var revokedReason: String? }

    /// Finds a token by its hash and locks it, so two concurrent refreshes cannot both rotate it.
    func lockToken(hash: String) async throws -> StoredToken? {
        guard let row = try await sql.raw("""
            SELECT id, family_id, user_id, expires_at <= now() AS expired, revoked_reason FROM refresh_tokens
            WHERE token_hash = \(bind: hash) FOR UPDATE
            """).first() else { return nil }
        return StoredToken(
            id: try row.decode(column: "id", as: UUID.self),
            familyID: EntityID(try row.decode(column: "family_id", as: UUID.self)),
            userID: try row.decode(column: "user_id", as: UUID?.self).map(EntityID.init),
            isExpired: try row.decode(column: "expired", as: Bool.self),
            revokedReason: try row.decode(column: "revoked_reason", as: String?.self)
        )
    }

    func familyID(tokenHash: String) async throws -> EntityID? {
        try await sql.raw("SELECT family_id FROM refresh_tokens WHERE token_hash = \(bind: tokenHash)").first()
            .map { EntityID(try $0.decode(column: "family_id", as: UUID.self)) }
    }

    func insertToken(id: UUID, familyID: EntityID, userID: EntityID, hash: String, expiresAt: Date, userAgent: String?) async throws {
        try await sql.raw("""
            INSERT INTO refresh_tokens (id, family_id, user_id, token_hash, expires_at, user_agent)
            VALUES (\(bind: id), \(bind: familyID.uuid), \(bind: userID.uuid), \(bind: hash), \(bind: expiresAt), \(bind: userAgent))
            """).run()
    }

    func markRotated(_ id: UUID, replacedBy newID: UUID) async throws {
        try await sql.raw("""
            UPDATE refresh_tokens SET used_at = now(), revoked_at = now(), revoked_reason = 'rotated', replaced_by_id = \(bind: newID)
            WHERE id = \(bind: id)
            """).run()
    }

    func revokeFamily(_ familyID: EntityID, _ reason: RevocationReason, userID: EntityID? = nil) async throws {
        var condition: SQLQueryString = "family_id = \(bind: familyID.uuid) AND revoked_at IS NULL"
        if let userID { condition += " AND user_id = \(bind: userID.uuid)" }
        try await sql.raw("UPDATE refresh_tokens SET revoked_at = now(), revoked_reason = \(bind: reason.rawValue) WHERE \(condition)").run()
    }

    func revokeAll(userID: EntityID, except familyID: EntityID? = nil, _ reason: RevocationReason) async throws {
        var condition: SQLQueryString = "user_id = \(bind: userID.uuid) AND revoked_at IS NULL"
        if let familyID { condition += " AND family_id <> \(bind: familyID.uuid)" }
        try await sql.raw("UPDATE refresh_tokens SET revoked_at = now(), revoked_reason = \(bind: reason.rawValue) WHERE \(condition)").run()
    }
}
