@testable import App
import Testing
import Vapor
import VaporTesting

/// Configuration for tests: no database or storage unless a test opts in.
extension AppConfig {
    static func test(databaseURL: String? = nil, timeout: Double = 0.5) -> AppConfig {
        AppConfig(
            host: "127.0.0.1",
            port: 8080,
            databaseURL: databaseURL,
            storageHealthcheckURL: nil,
            readinessTimeoutSeconds: timeout,
            serviceVersion: "test",
            jwtSigningKey: "test-only-signing-key-0123456789abcdef",
            bcryptCost: 4 // the minimum, to keep tests fast
        )
    }
}

/// Creates a `.testing` application, configures it and always shuts it down.
func withTestApp(
    config: AppConfig = .test(),
    _ body: (Application) async throws -> Void
) async throws {
    let app = try await Application.make(.testing)
    do {
        try await configure(app, config: config)
        try await body(app)
    } catch {
        try? await app.asyncShutdown()
        throw error
    }
    try await app.asyncShutdown()
}

/// Test double for a dependency check. Lives in Tests only; never used by the app.
struct StubReadinessCheck: ReadinessCheck {
    enum Behaviour: Sendable { case pass, fail(String), hang }
    let name: String
    let behaviour: Behaviour

    func check(_ request: Request) async throws {
        switch behaviour {
        case .pass: return
        case .fail(let reason): throw ReadinessFailure(reason)
        case .hang: try await Task.sleep(for: .seconds(30))
        }
    }
}
