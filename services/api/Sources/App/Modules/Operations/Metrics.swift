import CoreMetrics
import Crypto
import Prometheus
import Vapor

/// Prometheus metrics. Vapor records request counts and durations per route pattern; the counters
/// below add what those cannot show. Labels never hold IDs, addresses or emails.
enum AppMetrics {
    /// The metrics system of a process can only be set once, hence a lazy global.
    static let registry: PrometheusCollectorRegistry = {
        let registry = PrometheusCollectorRegistry()
        MetricsSystem.bootstrap(PrometheusMetricsFactory(registry: registry))
        return registry
    }()

    static func rateLimited(_ rule: String) { Counter(label: "kw_rate_limited_total", dimensions: [("rule", rule)]).increment() }
    static func loginFailed() { Counter(label: "kw_login_failures_total").increment() }
    static func progressEvents(_ status: ProgressEventResult.Status, _ count: Int) {
        Counter(label: "kw_progress_events_total", dimensions: [("status", status.rawValue)]).increment(by: count)
    }
}

/// `GET /metrics` for a Prometheus server that sends `METRICS_TOKEN` as a bearer token. Not part of
/// the public contract. Without a configured token the route does not exist.
struct MetricsController: RouteCollection {
    let token: String

    func boot(routes: any RoutesBuilder) throws {
        let expected = SHA256.hash(data: Data(token.utf8))
        routes.get("metrics") { request async throws in
            // Comparing digests takes the same time for every wrong token.
            guard let given = request.headers.bearerAuthorization?.token, SHA256.hash(data: Data(given.utf8)) == expected else { throw APIError.unauthorized("A metrics token is required") }
            var buffer: [UInt8] = []
            AppMetrics.registry.emit(into: &buffer)
            return Response(headers: ["Content-Type": "text/plain; version=0.0.4; charset=utf-8", "Cache-Control": "no-store"], body: .init(data: Data(buffer)))
        }
    }
}
