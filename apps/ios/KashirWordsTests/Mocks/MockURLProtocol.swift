import Foundation
@testable import KashirWords

/// TEST DOUBLE (iOS brief §6: "URLProtocol-based mock in tests only"). Serves canned HTTP
/// responses through a real `URLSession`, so `URLSessionTransport` and `APIClient` run unchanged.
/// Never compiled into the app.
final class MockServer: @unchecked Sendable {
    enum Reply {
        case json(Data, status: Int = 200, headers: [String: String] = [:])
        case status(Int, body: Data = Data(), headers: [String: String] = [:])
        case failure(URLError.Code)
    }

    private let lock = NSLock()
    /// Replies per path; the last one repeats once the queue is down to one.
    private var routes: [String: [Reply]] = [:]
    private(set) var requests: [URLRequest] = []

    func on(_ path: String, _ replies: Reply...) {
        lock.withLock { routes[path] = replies }
    }

    func requestCount(_ path: String) -> Int {
        lock.withLock { requests.filter { $0.url?.path == path }.count }
    }

    var requestedPaths: [String] {
        lock.withLock { requests.compactMap { $0.url?.path } }
    }

    func reset() {
        lock.withLock { requests = [] }
    }

    fileprivate func reply(to request: URLRequest) -> Reply {
        lock.withLock {
            requests.append(request)
            let path = request.url?.path ?? ""
            guard var queue = routes[path], let first = queue.first else {
                return .status(404, body: Data(#"{"code":"not_found","message":"no mock route"}"#.utf8))
            }
            if queue.count > 1 {
                queue.removeFirst()
                routes[path] = queue
            }
            return first
        }
    }

    /// A session whose every request is answered by this server.
    func session() -> URLSession {
        MockURLProtocol.server = self
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var server: MockServer?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let server = Self.server, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        func respond(_ status: Int, _ body: Data, _ headers: [String: String]) {
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
        switch server.reply(to: request) {
        case .json(let data, let status, let headers):
            respond(status, data, headers.merging(["Content-Type": "application/json"]) { $1 })
        case .status(let status, let body, let headers):
            respond(status, body, headers)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    override func stopLoading() {}
}
