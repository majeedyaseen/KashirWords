@testable import App
import Testing
import Vapor
import VaporTesting

@Suite("Health endpoints")
struct HealthTests {
    @Test("GET /v1/health/live returns 200 without touching dependencies")
    func live() async throws {
        try await withTestApp { app in
            app.readinessChecks = [StubReadinessCheck(name: "database", behaviour: .fail("down"))]
            try await app.testing().test(.GET, "v1/health/live") { res async throws in
                #expect(res.status == .ok)
                let body = try res.content.decode(LiveResponse.self)
                #expect(body == LiveResponse(status: "live", version: "test"))
            }
        }
    }

    @Test("GET /v1/health/ready returns 200 when every check passes")
    func readyWhenHealthy() async throws {
        try await withTestApp { app in
            app.readinessChecks = [
                StubReadinessCheck(name: "database", behaviour: .pass),
                StubReadinessCheck(name: "objectStorage", behaviour: .pass),
            ]
            try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                #expect(res.status == .ok)
                let body = try res.content.decode(ReadyResponse.self)
                #expect(body.status == "ready")
                #expect(body.checks.map(\.name) == ["database", "objectStorage"])
                #expect(body.checks.allSatisfy { $0.status == .up })
            }
        }
    }

    @Test("GET /v1/health/ready returns 503 with the contract Error body when a check fails")
    func readyWhenDependencyDown() async throws {
        try await withTestApp { app in
            app.readinessChecks = [
                StubReadinessCheck(name: "database", behaviour: .pass),
                StubReadinessCheck(name: "objectStorage", behaviour: .fail("connection refused")),
            ]
            try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                #expect(res.status == .serviceUnavailable)
                let body = try res.content.decode(ErrorBody.self)
                #expect(body.code == "not_ready")
                #expect(body.message.contains("objectStorage: connection refused"))
                #expect(!body.message.contains("database"))
                #expect(body.requestId == res.headers.first(name: "X-Request-ID"))
            }
        }
    }

    @Test("GET /v1/health/ready treats a slow check as down after the timeout")
    func readyTimesOut() async throws {
        try await withTestApp(config: .test(timeout: 0.2)) { app in
            app.readinessChecks = [StubReadinessCheck(name: "database", behaviour: .hang)]
            let clock = ContinuousClock()
            let start = clock.now
            try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                #expect(res.status == .serviceUnavailable)
                let body = try res.content.decode(ErrorBody.self)
                #expect(body.message.contains("database: timed out"))
            }
            #expect(start.duration(to: clock.now) < .seconds(5))
        }
    }

    @Test("Without DATABASE_URL, readiness reports the database as not configured")
    func readyWithoutDatabase() async throws {
        try await withTestApp { app in
            try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                #expect(res.status == .serviceUnavailable)
                let body = try res.content.decode(ErrorBody.self)
                #expect(body.message.contains("database: DATABASE_URL is not configured"))
            }
        }
    }
}
