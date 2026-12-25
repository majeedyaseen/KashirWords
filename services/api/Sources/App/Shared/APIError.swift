import PostgresNIO
import Vapor

/// Body of every error response — `components.schemas.Error` in `contracts/openapi.yaml`.
struct ErrorBody: Content, Equatable {
    var code: String
    var message: String
    var details: [ValidationIssue]?
    var requestId: String?
}

/// An error with a stable machine-readable `code` (contract: validation_failed, not_found,
/// forbidden, conflict, rate_limited, …).
struct APIError: AbortError {
    var status: HTTPResponseStatus
    var code: String
    var reason: String
    var details: [ValidationIssue]?
    var headers: HTTPHeaders = [:]

    static func badRequest(_ reason: String) -> APIError {
        APIError(status: .badRequest, code: "bad_request", reason: reason)
    }

    static func unauthorized(_ reason: String = "Sign in to continue", code: String = "unauthorized") -> APIError {
        APIError(status: .unauthorized, code: code, reason: reason)
    }

    static func forbidden(_ reason: String = "Your role does not allow this") -> APIError {
        APIError(status: .forbidden, code: "forbidden", reason: reason)
    }

    static func notFound(_ reason: String = "Not found") -> APIError {
        APIError(status: .notFound, code: "not_found", reason: reason)
    }

    static func conflict(_ reason: String, code: String = "conflict", details: [ValidationIssue]? = nil) -> APIError {
        APIError(status: .conflict, code: code, reason: reason, details: details)
    }

    static func preconditionFailed() -> APIError {
        APIError(status: .preconditionFailed, code: "precondition_failed", reason: "This item was changed by someone else. Reload it and try again.")
    }

    static func validation(_ issues: [ValidationIssue]) -> APIError {
        APIError(status: .unprocessableEntity, code: "validation_failed", reason: "Some fields are not valid", details: issues)
    }

    static func rateLimited(retryAfter seconds: Int) -> APIError {
        APIError(status: .tooManyRequests, code: "rate_limited", reason: "Too many attempts. Try again later.", headers: ["Retry-After": "\(seconds)"])
    }

    static func payloadTooLarge(_ reason: String) -> APIError {
        APIError(status: .payloadTooLarge, code: "payload_too_large", reason: reason)
    }

    static func unavailable(_ reason: String) -> APIError {
        APIError(status: .serviceUnavailable, code: "unavailable", reason: reason)
    }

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
        var details: [ValidationIssue]?
        var headers = HTTPHeaders()

        switch error {
        case let apiError as APIError:
            status = apiError.status
            code = apiError.code
            message = apiError.reason
            details = apiError.details
            headers = apiError.headers
        case let error as PSQLError where error.serverInfo?[.sqlState] == "23505":
            // Services check uniqueness first; this covers a race between two requests.
            status = .conflict
            code = "conflict"
            message = "Another item already uses one of these values"
        case let error as StorageUnavailable:
            request.logger.error("Object storage failed", metadata: ["error": "\(String(reflecting: error.underlying))"])
            status = .serviceUnavailable
            code = "unavailable"
            message = "File storage is not available right now. Try again."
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
            request.report(error, status: status)
        } else if status == .serviceUnavailable {
            request.logger.warning("Service unavailable", metadata: ["code": "\(code)", "reason": "\(message)"])
        } else {
            request.logger.debug("Request rejected", metadata: ["status": "\(status.code)", "code": "\(code)"])
        }

        let body = ErrorBody(code: code, message: message, details: details, requestId: request.requestID)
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
