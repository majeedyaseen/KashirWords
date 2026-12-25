import JWT
import Vapor

/// Authenticates an admin access token. Besides the signature and expiry, it checks in the database
/// that the user is active and the session has not been revoked, so logout, deactivation and role
/// changes take effect immediately instead of when the token expires.
struct AdminAuthMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let claims = try await request.accessTokenClaims()
        guard claims.typ == .admin, let userID = EntityID(claims.sub.value), let sessionID = EntityID(claims.sid),
              let principal = try await AuthRepository(sql: request.db.sql).principal(userID: userID, sessionID: sessionID)
        else { throw APIError.unauthorized("The session has ended. Sign in again.") }
        request.storage[AdminPrincipalKey.self] = principal
        return try await next.respond(to: request)
    }
}

/// Rejects callers whose roles lack `permission`.
struct RequirePermission: AsyncMiddleware {
    let permission: Permission

    init(_ permission: Permission) { self.permission = permission }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        try Actor.user(request.admin).require(permission)
        return try await next.respond(to: request)
    }
}

private struct AdminPrincipalKey: StorageKey { typealias Value = AdminPrincipal }

extension Request {
    /// The verified claims of the bearer token. Callers must still check the session in the database.
    func accessTokenClaims() async throws -> AccessTokenClaims {
        guard let token = headers.bearerAuthorization?.token else { throw APIError.unauthorized() }
        do {
            return try await application.jwt.keys.verify(token, as: AccessTokenClaims.self)
        } catch {
            throw APIError.unauthorized("The access token is invalid or has expired")
        }
    }

    var admin: AdminPrincipal {
        get throws {
            guard let principal = storage[AdminPrincipalKey.self] else { throw APIError.unauthorized() }
            return principal
        }
    }

    var changeContext: ChangeContext {
        get throws { ChangeContext(actor: .user(try admin), requestID: requestID) }
    }
}

extension RoutesBuilder {
    func requiring(_ permission: Permission) -> any RoutesBuilder { grouped(RequirePermission(permission)) }
}
