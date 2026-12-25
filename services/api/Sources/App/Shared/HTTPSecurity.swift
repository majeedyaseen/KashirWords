import Vapor

/// Headers for every response. The API serves JSON to programs, never pages, so a browser is told to
/// render, frame or guess nothing.
struct SecurityHeadersMiddleware: AsyncMiddleware {
    /// Only where HTTPS is certain (production): browsers remember it for a year.
    let strictTransportSecurity: Bool

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: "X-Frame-Options", value: "DENY")
        response.headers.replaceOrAdd(name: "Referrer-Policy", value: "no-referrer")
        response.headers.replaceOrAdd(name: "Content-Security-Policy", value: "default-src 'none'; frame-ancestors 'none'")
        if strictTransportSecurity {
            response.headers.replaceOrAdd(name: "Strict-Transport-Security", value: "max-age=31536000")
        }
        return response
    }
}

/// Lets browser pages of exactly the configured origins (Studio) call the API. Tokens travel in the
/// Authorization header, so cookies are never allowed. No origins: no CORS at all.
struct CORSOriginsMiddleware: AsyncMiddleware {
    let origins: Set<String>

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard !origins.isEmpty else { return try await next.respond(to: request) }
        let origin = request.headers.first(name: .origin).flatMap { origins.contains($0) ? $0 : nil }
        let isPreflight = request.method == .OPTIONS && request.headers.contains(name: "Access-Control-Request-Method")

        let response = isPreflight ? Response(status: .noContent) : try await next.respond(to: request)
        response.headers.add(name: .vary, value: "Origin")
        guard let origin else { return response }
        response.headers.replaceOrAdd(name: .accessControlAllowOrigin, value: origin)
        if isPreflight {
            response.headers.replaceOrAdd(name: .accessControlAllowMethods, value: "GET, POST, PUT, PATCH, DELETE")
            response.headers.replaceOrAdd(name: .accessControlAllowHeaders, value: "Authorization, Content-Type, If-Match, If-None-Match, X-Request-ID")
            response.headers.replaceOrAdd(name: .accessControlMaxAge, value: "600")
        } else {
            response.headers.replaceOrAdd(name: .accessControlExpose, value: "ETag, Retry-After, X-Request-ID")
        }
        return response
    }

    /// Parses `CORS_ALLOWED_ORIGINS`: comma-separated origins such as `https://studio.example`.
    static func parse(_ raw: String, requireHTTPS: Bool) throws -> [String] {
        try raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { value in
            guard let url = URLComponents(string: value), let scheme = url.scheme, let host = url.host, !host.isEmpty, !host.contains("*"),
                  ["http", "https"].contains(scheme), scheme == "https" || !requireHTTPS,
                  url.path.isEmpty, url.query == nil, url.fragment == nil, url.user == nil, value == value.lowercased()
            else { throw ConfigurationError.invalid(key: "CORS_ALLOWED_ORIGINS", value: value) }
            return value
        }
    }
}
