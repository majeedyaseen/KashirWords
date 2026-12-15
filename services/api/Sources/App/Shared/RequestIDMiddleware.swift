import Vapor

/// Assigns every request an ID, echoes it in `X-Request-ID`, and attaches it to the request
/// logger as `request-id`. A well-formed incoming `X-Request-ID` (e.g. from Studio or a proxy)
/// is reused so a request can be traced across services.
struct RequestIDMiddleware: AsyncMiddleware {
    static let headerName = "X-Request-ID"
    static let maxLength = 128

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let id = Self.accept(request.headers.first(name: Self.headerName)) ?? request.id
        request.requestID = id
        request.logger[metadataKey: "request-id"] = .string(id)
        let response = try await next.respond(to: request)
        response.headers.replaceOrAdd(name: Self.headerName, value: id)
        return response
    }

    /// Returns the incoming ID if it is safe to log and echo, otherwise nil.
    static func accept(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty, raw.count <= maxLength else { return nil }
        let allowed = raw.unicodeScalars.allSatisfy { scalar in
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", "-", "_", ".": true
            default: false
            }
        }
        return allowed ? raw : nil
    }
}

extension Request {
    private struct RequestIDKey: StorageKey { typealias Value = String }

    /// The ID assigned by `RequestIDMiddleware` (falls back to Vapor's own request ID).
    var requestID: String {
        get { storage[RequestIDKey.self] ?? id }
        set { storage[RequestIDKey.self] = newValue }
    }
}
