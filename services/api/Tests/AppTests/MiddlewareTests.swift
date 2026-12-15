@testable import App
import Testing
import Vapor
import VaporTesting

@Suite("Request IDs and error format")
struct MiddlewareTests {
    @Test("Every response carries a generated X-Request-ID")
    func generatesRequestID() async throws {
        try await withTestApp { app in
            try await app.testing().test(.GET, "v1/health/live") { res async in
                let id = res.headers.first(name: "X-Request-ID")
                #expect(id != nil)
                #expect(id?.isEmpty == false)
            }
        }
    }

    @Test("A well-formed incoming X-Request-ID is echoed back")
    func echoesIncomingRequestID() async throws {
        try await withTestApp { app in
            try await app.testing().test(.GET, "v1/health/live", headers: ["X-Request-ID": "studio-abc_123.4"]) { res async in
                #expect(res.headers.first(name: "X-Request-ID") == "studio-abc_123.4")
            }
        }
    }

    @Test("A malformed incoming X-Request-ID is replaced", arguments: [
        "has spaces", "line\nbreak", "quote\"", String(repeating: "a", count: 129),
    ])
    func rejectsMalformedRequestID(_ incoming: String) async throws {
        #expect(RequestIDMiddleware.accept(incoming) == nil)
    }

    @Test("Unknown routes return 404 in the contract Error format")
    func notFoundFormat() async throws {
        try await withTestApp { app in
            try await app.testing().test(.GET, "v1/does-not-exist") { res async throws in
                #expect(res.status == .notFound)
                #expect(res.headers.contentType == .json)
                let body = try res.content.decode(ErrorBody.self)
                #expect(body.code == "not_found")
                #expect(body.requestId == res.headers.first(name: "X-Request-ID"))
            }
        }
    }

    @Test("Status codes map to the contract's error codes")
    func codeMapping() {
        #expect(APIErrorMiddleware.code(for: .unprocessableEntity) == "validation_failed")
        #expect(APIErrorMiddleware.code(for: .forbidden) == "forbidden")
        #expect(APIErrorMiddleware.code(for: .conflict) == "conflict")
        #expect(APIErrorMiddleware.code(for: .tooManyRequests) == "rate_limited")
        #expect(APIErrorMiddleware.code(for: .notFound) == "not_found")
    }
}
