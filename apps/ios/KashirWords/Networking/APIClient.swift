import Foundation

enum APIError: Error, Equatable, LocalizedError {
    /// The server answered with a non-success status; `body` is the contract `Error` if it sent one.
    case http(status: Int, body: Contract.ErrorBody?)
    case invalidResponse
    case invalidURL(String)
    case decoding(String)
    /// The request never got an HTTP answer (offline, timeout, connection lost).
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .http(let status, let body):
            return "Server returned \(status)" + (body.map { ": \($0.code) \($0.message)" } ?? "")
        case .invalidResponse: return "The server's response was not HTTP"
        case .invalidURL(let url): return "Not a usable URL: \(url)"
        case .decoding(let message): return "Could not read the server's response: \(message)"
        case .transport(let message): return "Network unavailable: \(message)"
        }
    }

    /// Worth trying again later in the same sync: network trouble, timeouts, throttling and
    /// server errors. Client errors (404, 422, …) will not change on retry.
    var isRetryable: Bool {
        switch self {
        case .transport: return true
        case .http(let status, _): return status == 408 || status == 429 || status >= 500
        default: return false
        }
    }
}

enum ManifestResponse: Equatable, Sendable {
    case notModified
    case manifest(Contract.ContentManifest, raw: Data, etag: String?)
}

/// Typed access to the public learner endpoints of `contracts/openapi.yaml`.
struct APIClient: Sendable {
    let baseURL: URL
    let transport: any HTTPTransport

    init(baseURL: URL, transport: any HTTPTransport = URLSessionTransport()) {
        self.baseURL = baseURL
        self.transport = transport
    }

    /// `GET /content/manifest`, conditional on the last ETag.
    func contentManifest(ifNoneMatch etag: String?) async throws -> ManifestResponse {
        var request = URLRequest(url: endpoint("content/manifest"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let (data, response) = try await perform(request, accepting: [200, 304])
        if response.statusCode == 304 {
            return .notModified
        }
        do {
            let manifest = try JSONDecoder().decode(Contract.ContentManifest.self, from: data)
            return .manifest(manifest, raw: data, etag: response.value(forHTTPHeaderField: "ETag"))
        } catch {
            throw APIError.decoding(String(describing: error))
        }
    }

    /// Fetches bytes from a URL given by the server (package or asset). Relative URLs resolve
    /// against the API base URL; only http(s) is accepted.
    func download(_ urlString: String) async throws -> Data {
        let url = try resolve(urlString)
        let (data, _) = try await perform(URLRequest(url: url), accepting: [200])
        return data
    }

    func resolve(_ urlString: String) throws -> URL {
        // Relative paths resolve under the API root ("assets/x" → ".../v1/assets/x"), which
        // needs a trailing slash on the base for RFC 3986 resolution.
        let root = baseURL.absoluteString.hasSuffix("/") ? baseURL : baseURL.appendingPathComponent("")
        guard let url = URL(string: urlString, relativeTo: root)?.absoluteURL,
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host != nil else {
            throw APIError.invalidURL(urlString)
        }
        return url
    }

    private func endpoint(_ path: String) -> URL {
        baseURL.appendingPathComponent(path)
    }

    private func perform(_ request: URLRequest, accepting statuses: Set<Int>) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
        guard statuses.contains(response.statusCode) else {
            throw APIError.http(status: response.statusCode, body: try? JSONDecoder().decode(Contract.ErrorBody.self, from: data))
        }
        return (data, response)
    }
}
