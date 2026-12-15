import Fluent
import SQLKit
import Vapor

/// A dependency that must be reachable before the API reports ready.
protocol ReadinessCheck: Sendable {
    var name: String { get }
    /// Throws if the dependency is unavailable.
    func check(_ request: Request) async throws
}

/// Runs `SELECT 1` against the configured PostgreSQL database.
struct DatabaseReadinessCheck: ReadinessCheck {
    let name = "database"

    func check(_ request: Request) async throws {
        guard let sql = request.db as? any SQLDatabase else {
            throw ReadinessFailure("database driver does not support SQL")
        }
        try await sql.raw("SELECT 1").run()
    }
}

/// Probes an HTTP health URL (the storage server's health URL until B3 adds a signed HeadBucket).
struct HTTPReadinessCheck: ReadinessCheck {
    let name: String
    let url: String

    func check(_ request: Request) async throws {
        let response = try await request.client.get(URI(string: url))
        guard (200..<300).contains(response.status.code) else {
            throw ReadinessFailure("HTTP \(response.status.code)")
        }
    }
}

/// Reports a dependency whose configuration is missing as not ready.
struct NotConfiguredReadinessCheck: ReadinessCheck {
    let name: String
    let variable: String

    func check(_ request: Request) async throws {
        throw ReadinessFailure("\(variable) is not configured")
    }
}

struct ReadinessFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct ReadinessTimeout: Error, CustomStringConvertible {
    var description: String { "timed out" }
}

extension Application {
    private struct ReadinessChecksKey: StorageKey { typealias Value = [any ReadinessCheck] }

    /// Checks evaluated by `GET /v1/health/ready`. Set by `configure`.
    var readinessChecks: [any ReadinessCheck] {
        get { storage[ReadinessChecksKey.self] ?? [] }
        set { storage[ReadinessChecksKey.self] = newValue }
    }
}
