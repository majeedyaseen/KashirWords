@testable import App
import Fluent
import Foundation
import Testing
import Vapor
import VaporTesting

/// Runs only when TEST_DATABASE_URL points at a disposable PostgreSQL database
/// (e.g. the Docker stack: see services/api/README.md). Skipped otherwise — never faked.
@Suite(
    "PostgreSQL integration",
    .enabled(if: ProcessInfo.processInfo.environment["TEST_DATABASE_URL"] != nil, "TEST_DATABASE_URL not set")
)
struct DatabaseIntegrationTests {
    let databaseURL = ProcessInfo.processInfo.environment["TEST_DATABASE_URL"] ?? ""

    @Test("Readiness reports the real database as up")
    func readyAgainstPostgres() async throws {
        try await withTestApp(config: .test(databaseURL: databaseURL, timeout: 5)) { app in
            try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                #expect(res.status == .ok)
                let body = try res.content.decode(ReadyResponse.self)
                #expect(body.checks.map(\.name) == ["database"])
                #expect(body.checks.first?.status == .up)
            }
        }
    }

    @Test("Migrations run up and down cleanly")
    func migrationsUpAndDown() async throws {
        try await withTestApp(config: .test(databaseURL: databaseURL, timeout: 5)) { app in
            try await app.autoMigrate()
            try await app.autoRevert()
        }
    }
}
