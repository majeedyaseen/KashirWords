import Vapor

/// Body of every error response — `components.schemas.Error` in `contracts/openapi.yaml`.
struct ErrorBody: Content, Equatable {
    var code: String
    var message: String
    var requestId: String?
}

/// An error with a stable machine-readable `code` (contract: validation_failed, not_found,
/// forbidden, conflict, rate_limited, …).
struct APIError: AbortError {
    var status: HTTPResponseStatus
    var code: String
    var reason: String

    static func notReady(_ reason: String) -> APIError {
        APIError(status: .serviceUnavailable, code: "not_ready", reason: reason)
    }
}

/// Converts any thrown error into the contract's `Error` JSON, including the request ID.
/// Internal error details are only exposed outside production.
struct APIErrorMiddleware: AsyncMiddleware {
    let environment: Environment

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        do {
            return try await next.respond(to: request)
        } catch {
            return makeResponse(for: error, request: request)
        }
    }

    func makeResponse(for error: any Error, request: Request) -> Response {
        let status: HTTPResponseStatus
        let code: String
        let message: String
        var headers = HTTPHeaders()

        switch error {
        case let apiError as APIError:
            status = apiError.status
            code = apiError.code
            message = apiError.reason
        case let abort as any AbortError:
            status = abort.status
            code = Self.code(for: abort.status)
            message = abort.reason
            headers = abort.headers
        default:
            status = .internalServerError
            code = "internal_error"
            message = environment.isRelease ? "An internal error occurred." : String(describing: error)
        }

        if status.code >= 500, status != .serviceUnavailable {
            request.logger.error("Request failed", metadata: ["status": "\(status.code)", "code": "\(code)", "error": "\(String(reflecting: error))"])
        } else if status == .serviceUnavailable {
            request.logger.warning("Service unavailable", metadata: ["code": "\(code)", "reason": "\(message)"])
        } else {
            request.logger.debug("Request rejected", metadata: ["status": "\(status.code)", "code": "\(code)"])
        }

        let body = ErrorBody(code: code, message: message, requestId: request.requestID)
        let response = Response(status: status, headers: headers)
        do {
            try response.content.encode(body, as: .json)
        } catch {
            response.body = .init(string: #"{"code":"internal_error","message":"Failed to encode error"}"#)
            response.headers.contentType = .json
        }
        return response
    }

    static func code(for status: HTTPResponseStatus) -> String {
        switch status {
        case .badRequest: "bad_request"
        case .unauthorized: "unauthorized"
        case .forbidden: "forbidden"
        case .notFound: "not_found"
        case .methodNotAllowed: "method_not_allowed"
        case .conflict: "conflict"
        case .payloadTooLarge: "payload_too_large"
        case .unsupportedMediaType: "unsupported_media_type"
        case .unprocessableEntity: "validation_failed"
        case .tooManyRequests: "rate_limited"
        case .serviceUnavailable: "unavailable"
        default: status.code >= 500 ? "internal_error" : "bad_request"
        }
    }
}
