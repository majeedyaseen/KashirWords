import Vapor

/// `GET /v1/health/live` and `GET /v1/health/ready` (contracts/openapi.yaml, tag `health`).
struct HealthController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.get("live", use: live)
        routes.get("ready", use: ready)
    }

    /// Liveness: the process is running and serving HTTP. Never touches dependencies.
    func live(_ request: Request) async throws -> LiveResponse {
        LiveResponse(status: "live", version: request.application.appConfig.serviceVersion)
    }

    /// Readiness: every configured dependency answered within the timeout. 503 otherwise, with
    /// the contract `Error` body; the failing check names are in the message.
    func ready(_ request: Request) async throws -> ReadyResponse {
        let config = request.application.appConfig
        let results = await Self.run(
            request.application.readinessChecks,
            request: request,
            timeoutSeconds: config.readinessTimeoutSeconds
        )
        let failed = results.filter { $0.status == .down }
        guard failed.isEmpty else {
            for result in failed {
                request.logger.warning("Readiness check failed", metadata: [
                    "check": "\(result.name)",
                    "error": "\(result.error ?? "unknown")",
                ])
            }
            let summary = failed.map { "\($0.name): \($0.error ?? "down")" }.joined(separator: "; ")
            throw APIError.notReady("Service not ready (\(summary))")
        }
        return ReadyResponse(status: "ready", version: config.serviceVersion, checks: results)
    }

    static func run(
        _ checks: [any ReadinessCheck],
        request: Request,
        timeoutSeconds: Double
    ) async -> [CheckResult] {
        await withTaskGroup(of: (Int, CheckResult).self) { group in
            for (index, check) in checks.enumerated() {
                group.addTask {
                    let clock = ContinuousClock()
                    let start = clock.now
                    do {
                        try await withTimeout(seconds: timeoutSeconds) {
                            try await check.check(request)
                        }
                        return (index, CheckResult(name: check.name, status: .up, durationMs: start.duration(to: clock.now).milliseconds, error: nil))
                    } catch {
                        return (index, CheckResult(name: check.name, status: .down, durationMs: start.duration(to: clock.now).milliseconds, error: String(describing: error)))
                    }
                }
            }
            var results = [(Int, CheckResult)]()
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}

struct LiveResponse: Content, Equatable {
    var status: String
    var version: String
}

struct ReadyResponse: Content, Equatable {
    var status: String
    var version: String
    var checks: [CheckResult]
}

struct CheckResult: Content, Equatable {
    enum Status: String, Codable, Sendable { case up, down }
    var name: String
    var status: Status
    var durationMs: Int
    var error: String?
}

/// Runs `operation`, throwing `ReadinessTimeout` if it does not finish in time.
func withTimeout(seconds: Double, _ operation: @escaping @Sendable () async throws -> Void) async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
            throw ReadinessTimeout()
        }
        defer { group.cancelAll() }
        try await group.next()
    }
}

extension Duration {
    var milliseconds: Int {
        let (seconds, attoseconds) = components
        return Int(seconds) * 1000 + Int(attoseconds / 1_000_000_000_000_000)
    }
}
