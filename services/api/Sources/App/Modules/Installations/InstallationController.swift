import Vapor

/// `POST /installations`: an anonymous app installation gets its own session (ADR-0005).
struct InstallationController: RouteCollection {
    /// Contract `InstallationRegistration`.
    struct Registration: Decodable {
        enum Platform: String, Decodable { case ios }
        var installationId: EntityID
        var platform: Platform
        var appVersion: String
    }

    func boot(routes: any RoutesBuilder) throws {
        routes.post("installations") { request async throws in
            try await request.application.rateLimiter.hit("register:\(request.clientAddress)", request.application.appConfig.rateLimits.registrationPerIP)
            let body = try request.jsonBody(Registration.self)
            var validator = Validator()
            let appVersion = validator.text(body.appVersion, "appVersion", max: 32)
            try validator.throwIfInvalid()

            let pair: TokenPair = try await request.db.transaction { database in
                let sql = database.sql
                guard try await sql.raw("""
                    INSERT INTO installations (id, platform, app_version) VALUES (\(bind: body.installationId.uuid), \(bind: body.platform.rawValue), \(bind: appVersion))
                    ON CONFLICT (id) DO NOTHING RETURNING id
                    """).first() != nil
                else { throw APIError.conflict("This installation is already registered") }
                return try await AuthService(request: request).issue(sql: sql, .installation(body.installationId), familyID: .random(), tokenID: UUID())
            }
            return try Response.json(pair, status: .created)
        }
    }
}

/// Authenticates an installation's access token and checks that its session is still live.
struct InstallationAuthMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let claims = try await request.accessTokenClaims()
        guard claims.typ == .installation, let id = EntityID(claims.sub.value), let sessionID = EntityID(claims.sid),
              try await AuthRepository(sql: request.db.sql).isLive(installationID: id, sessionID: sessionID)
        else { throw APIError.unauthorized("The session has ended") }
        request.storage[InstallationKey.self] = id
        return try await next.respond(to: request)
    }
}

private struct InstallationKey: StorageKey { typealias Value = EntityID }

extension Request {
    var installationID: EntityID {
        get throws {
            guard let id = storage[InstallationKey.self] else { throw APIError.unauthorized() }
            return id
        }
    }
}
