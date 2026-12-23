import Fluent
import JWT
import SQLKit
import Vapor

/// Admin sign-in, refresh rotation with reuse detection, sign-out and password change.
struct AuthService {
    let request: Request

    private var app: Application { request.application }
    private var config: AppConfig { app.appConfig }

    func login(email: String, password: String) async throws -> TokenPair {
        let address = request.clientAddress
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        try await app.rateLimiter.hit("login-ip:\(address)", config.rateLimits.loginPerIP)
        try await app.rateLimiter.hit("login:\(email.lowercased())|\(address)", config.rateLimits.loginPerEmailAndIP)

        let credentials = try await AuthRepository(sql: request.db.sql).activeCredentials(email: email)
        let matches = try await app.passwordHasher.verify(password, against: credentials?.passwordHash ?? app.decoyPasswordHash)
        guard let credentials, matches else {
            request.logger.notice("Admin login failed", metadata: ["client": "\(address)"])
            throw APIError.unauthorized("The email or password is wrong", code: "invalid_credentials")
        }
        return try await request.db.transaction { database in
            let sql = database.sql
            try await sql.raw("UPDATE users SET last_login_at = now() WHERE id = \(bind: credentials.id.uuid)").run()
            return try await issue(sql: sql, userID: credentials.id, familyID: .random(), tokenID: UUID())
        }
    }

    private enum RefreshOutcome: Sendable { case issued(TokenPair), reused, invalid }

    func refresh(_ token: String) async throws -> TokenPair {
        let hash = OpaqueToken.hash(token)
        if let family = try await AuthRepository(sql: request.db.sql).familyID(tokenHash: hash) {
            try await app.rateLimiter.hit("refresh:\(family)", config.rateLimits.refreshPerFamily)
        }
        // The outcome is returned, not thrown, so that revoking a reused family is committed.
        let outcome: RefreshOutcome = try await request.db.transaction { database in
            let repository = AuthRepository(sql: database.sql)
            guard let stored = try await repository.lockToken(hash: hash) else { return .invalid }
            if stored.revokedReason == AuthRepository.RevocationReason.rotated.rawValue {
                try await repository.revokeFamily(stored.familyID, .reused)
                return .reused
            }
            // Installation tokens arrive with B4.
            guard stored.revokedReason == nil, !stored.isExpired, let userID = stored.userID,
                  try await repository.principal(userID: userID, sessionID: stored.familyID) != nil
            else { return .invalid }
            let newID = UUID()
            let pair = try await issue(sql: database.sql, userID: userID, familyID: stored.familyID, tokenID: newID)
            try await repository.markRotated(stored.id, replacedBy: newID)
            return .issued(pair)
        }
        switch outcome {
        case .issued(let pair): return pair
        case .reused:
            request.logger.warning("A used refresh token was presented again; its session was revoked")
            throw APIError.unauthorized("This session was ended for safety. Sign in again.", code: "refresh_token_reused")
        case .invalid:
            throw APIError.unauthorized("The session has ended. Sign in again.", code: "refresh_token_invalid")
        }
    }

    /// Revokes the family of `refreshToken` (only if it belongs to the caller) or the current session.
    func logout(_ principal: AdminPrincipal, refreshToken: String?) async throws {
        let repository = AuthRepository(sql: request.db.sql)
        if let refreshToken {
            if let family = try await repository.familyID(tokenHash: OpaqueToken.hash(refreshToken)) {
                try await repository.revokeFamily(family, .logout, userID: principal.id)
            }
        } else {
            try await repository.revokeFamily(principal.sessionID, .logout)
        }
    }

    func changePassword(_ principal: AdminPrincipal, current: String, new: String) async throws {
        try await app.rateLimiter.hit("password:\(principal.id)", config.rateLimits.passwordChangePerUser)
        var validator = Validator()
        PasswordHasher.validate(new, field: "newPassword", &validator)
        if new == current { validator.fail("newPassword", "invalid_value", "Must differ from the current password") }
        try validator.throwIfInvalid()

        guard let stored = try await AuthRepository(sql: request.db.sql).passwordHash(userID: principal.id),
              try await app.passwordHasher.verify(current, against: stored)
        else { throw APIError.unauthorized("The current password is wrong", code: "invalid_credentials") }

        let hash = try await app.passwordHasher.hash(new)
        let context = try request.changeContext
        try await request.db.transaction { database in
            let sql = database.sql
            try await sql.raw("UPDATE users SET password_hash = \(bind: hash), password_changed_at = now() WHERE id = \(bind: principal.id.uuid)").run()
            try await AuthRepository(sql: sql).revokeAll(userID: principal.id, except: principal.sessionID, .passwordChanged)
            try await AuditLog(sql: sql).record("user.passwordChanged", .user, id: principal.id, context: context)
        }
    }

    private func issue(sql: any SQLDatabase, userID: EntityID, familyID: EntityID, tokenID: UUID) async throws -> TokenPair {
        // Whole seconds, so the response and the token's `exp` agree.
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let accessExpiry = now.addingTimeInterval(TimeInterval(config.accessTokenTTL))
        let refreshExpiry = now.addingTimeInterval(TimeInterval(config.refreshTokenTTL))
        let repository = AuthRepository(sql: sql)
        let refreshToken = OpaqueToken.generate()
        try await repository.insertToken(
            id: tokenID, familyID: familyID, userID: userID, hash: OpaqueToken.hash(refreshToken), expiresAt: refreshExpiry,
            userAgent: request.headers.first(name: .userAgent).map { String($0.unicodeScalars.filter { $0 != "\0" }.prefix(512).map(Character.init)) }
        )
        let claims = AccessTokenClaims(
            sub: .init(value: userID.description), typ: .admin, sid: familyID.description,
            roles: try await repository.roles(userID: userID).sorted { $0.rawValue < $1.rawValue }, scope: "admin",
            iat: .init(value: now), exp: .init(value: accessExpiry),
            iss: .init(value: AccessTokenClaims.issuer), aud: .init(value: AccessTokenClaims.audience)
        )
        return TokenPair(
            accessToken: try await app.jwt.keys.sign(claims),
            accessTokenExpiresAt: accessExpiry,
            refreshToken: refreshToken,
            refreshTokenExpiresAt: refreshExpiry
        )
    }
}
