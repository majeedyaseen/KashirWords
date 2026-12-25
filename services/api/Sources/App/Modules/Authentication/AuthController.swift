import Vapor

struct AuthController: RouteCollection {
    struct LoginRequest: Decodable { var email: String; var password: String }
    struct RefreshRequest: Decodable { var refreshToken: String }
    struct LogoutRequest: Decodable { var refreshToken: String? }
    struct PasswordChangeRequest: Decodable { var currentPassword: String; var newPassword: String }

    func boot(routes: any RoutesBuilder) throws {
        routes.post("login") { request async throws in
            let body = try request.jsonBody(LoginRequest.self)
            var validator = Validator()
            validator.text(body.email, "email", max: 254)
            if body.password.isEmpty { validator.fail("password", "required", "Must not be empty") }
            if body.password.unicodeScalars.count > PasswordHasher.maximumLength { validator.fail("password", "too_long", "Is too long") }
            try validator.throwIfInvalid()
            return try Response.json(try await AuthService(request: request).login(email: body.email, password: body.password))
        }
        routes.post("refresh") { request async throws in
            let body = try request.jsonBody(RefreshRequest.self)
            return try Response.json(try await AuthService(request: request).refresh(body.refreshToken))
        }

        let signedIn = routes.grouped(AdminAuthMiddleware())
        signedIn.post("logout") { request async throws in
            let hasBody = (request.body.data?.readableBytes ?? 0) > 0
            let token = hasBody ? try request.jsonBody(LogoutRequest.self).refreshToken : nil
            try await AuthService(request: request).logout(try request.admin, refreshToken: token)
            return Response(status: .noContent)
        }
        signedIn.get("me") { request async throws in
            guard let user = try await UserRepository(sql: request.db.sql).find(try request.admin.id) else { throw APIError.unauthorized() }
            return try Response.json(user)
        }
        signedIn.post("password") { request async throws in
            let body = try request.jsonBody(PasswordChangeRequest.self)
            try await AuthService(request: request).changePassword(try request.admin, current: body.currentPassword, new: body.newPassword)
            return Response(status: .noContent)
        }
    }
}
