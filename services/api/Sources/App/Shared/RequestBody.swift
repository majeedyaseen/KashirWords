import NIOFoundationCompat
import Vapor

extension Request {
    /// Decodes a JSON body. Malformed JSON → 400 `bad_request`; well-formed JSON of the wrong shape
    /// → 422 `validation_failed` naming the field (docs/API_CONTRACT.md §4).
    func jsonBody<T: Decodable>(_ type: T.Type) throws -> T {
        if let contentType = headers.contentType, contentType.subType != "json" {
            throw APIError(status: .unsupportedMediaType, code: "unsupported_media_type", reason: "Send application/json")
        }
        guard let buffer = body.data, buffer.readableBytes > 0 else {
            throw APIError.badRequest("A JSON body is required")
        }
        do {
            return try CanonicalJSON.decoder.decode(type, from: Data(buffer: buffer))
        } catch let error as DecodingError {
            throw Self.translate(error)
        }
    }

    static func translate(_ error: DecodingError) -> APIError {
        func issue(_ path: [any CodingKey], _ code: String, _ message: String) -> APIError {
            .validation([ValidationIssue(code: code, message: message, field: path.bracketPath)])
        }
        switch error {
        case .keyNotFound(let key, let context):
            return issue(context.codingPath + [key], "required", "This field is required")
        case .valueNotFound(_, let context):
            return issue(context.codingPath, "required", "Must not be null")
        case .typeMismatch(_, let context):
            return issue(context.codingPath, "invalid_value", "Has the wrong type")
        case .dataCorrupted(let context) where !context.codingPath.isEmpty:
            return issue(context.codingPath, "invalid_value", "Has an unknown or invalid value")
        default:
            return .badRequest("The body is not valid JSON")
        }
    }

    /// The `{id}` path parameter. An ID that is not a UUID cannot exist → 404.
    func entityID(_ name: String = "id") throws -> EntityID {
        guard let id = parameters.get(name).flatMap({ EntityID($0) }) else { throw APIError.notFound() }
        return id
    }

    /// A query parameter; empty counts as absent.
    func queryValue(_ name: String) throws -> String? {
        guard let raw = query[String.self, at: name], !raw.isEmpty else { return nil }
        guard !raw.unicodeScalars.contains("\0") else { throw APIError.badRequest("Query parameter \(name) is invalid") }
        return raw
    }

    func queryID(_ name: String) throws -> EntityID? {
        guard let raw = try queryValue(name) else { return nil }
        guard let id = EntityID(raw) else { throw APIError.badRequest("Query parameter \(name) must be a UUID") }
        return id
    }

    func queryEnum<E: RawRepresentable>(_ name: String, _ type: E.Type) throws -> E? where E.RawValue == String {
        guard let raw = try queryValue(name) else { return nil }
        guard let value = E(rawValue: raw) else { throw APIError.badRequest("Query parameter \(name) has an unknown value") }
        return value
    }

    /// The revision in `If-Match` (`"<revision>"`). Missing → 428; anything else that cannot match → 412.
    func ifMatchRevision() throws -> Int {
        guard let raw = headers.first(name: .ifMatch)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else {
            throw APIError(status: .preconditionRequired, code: "precondition_required", reason: "Send the entity's ETag in If-Match")
        }
        guard raw.count > 2, raw.hasPrefix("\""), raw.hasSuffix("\""), let revision = Int(raw.dropFirst().dropLast()) else {
            throw APIError.preconditionFailed()
        }
        return revision
    }
}

/// An entity with an optimistic-concurrency counter.
protocol Revisioned { var revision: Int { get } }

extension Response {
    /// A JSON response, with `ETag: "<revision>"` for editable entities.
    static func json(_ value: some Encodable, status: HTTPResponseStatus = .ok) throws -> Response {
        let response = Response(status: status, body: .init(data: try CanonicalJSON.encoder.encode(value)))
        response.headers.contentType = .json
        response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        if let entity = value as? any Revisioned {
            response.headers.replaceOrAdd(name: .eTag, value: "\"\(entity.revision)\"")
        }
        return response
    }
}
