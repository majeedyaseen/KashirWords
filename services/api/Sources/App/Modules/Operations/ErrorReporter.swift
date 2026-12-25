import AsyncHTTPClient
import Foundation
import NIOCore
import Vapor

/// What an error report says. Deliberately little: no request body, address, account, query or error
/// text, because reports leave our servers. The request ID leads to the full entry in the logs.
struct ErrorReport: Codable, Equatable, Sendable {
    var service = "kashir-words-api"
    var environment: String
    var version: String
    var occurredAt: Date
    var requestId: String
    var method: String
    /// The route's pattern, e.g. `/v1/admin/words/:id`; never the actual path.
    var route: String
    var status: UInt
    var errorType: String
    /// Equal errors since the last report that were not sent separately.
    var suppressed: Int
    /// A one-line summary, the field chat webhooks display.
    var text: String
}

/// Where unexpected errors are reported, besides the log. Integration boundary: another monitoring
/// service is another implementation.
protocol ErrorReporter: Sendable {
    func send(_ report: ErrorReport) async throws
}

/// Posts each report as JSON to `ERROR_WEBHOOK_URL`.
struct WebhookErrorReporter: ErrorReporter {
    let url: String
    let client: HTTPClient

    struct Refused: Error { var status: UInt }

    func send(_ report: ErrorReport) async throws {
        var request = HTTPClientRequest(url: url)
        request.method = .POST
        request.headers.add(name: "Content-Type", value: "application/json")
        request.body = .bytes(ByteBuffer(data: try CanonicalJSON.encoder.encode(report)))
        let response = try await client.execute(request, timeout: .seconds(5))
        guard (200..<300).contains(response.status.code) else { throw Refused(status: response.status.code) }
    }
}

/// Sends at most one report per route and error type per minute, so an outage does not become a
/// flood, and never delays or changes the response.
actor ErrorReporting {
    private let reporter: any ErrorReporter
    private let interval: TimeInterval
    private var recent: [String: (sentAt: Date, suppressed: Int)] = [:]

    init(_ reporter: any ErrorReporter, interval: TimeInterval = 60) {
        self.reporter = reporter
        self.interval = interval
    }

    func report(_ report: ErrorReport, logger: Logger) async {
        let key = "\(report.method) \(report.route) \(report.errorType)"
        if let last = recent[key], report.occurredAt.timeIntervalSince(last.sentAt) < interval {
            recent[key] = (last.sentAt, last.suppressed + 1)
            return
        }
        var report = report
        report.suppressed = recent[key]?.suppressed ?? 0
        recent[key] = (report.occurredAt, 0)
        do {
            try await reporter.send(report)
        } catch {
            // The type only: a client error can contain the webhook address, which is a secret.
            logger.warning("Sending an error report failed", metadata: ["error": "\(type(of: error))"])
        }
    }
}

extension Application {
    private struct ErrorReportingKey: StorageKey { typealias Value = ErrorReporting }

    /// nil: errors are only logged.
    var errorReporting: ErrorReporting? {
        get { storage[ErrorReportingKey.self] }
        set { storage[ErrorReportingKey.self] = newValue }
    }
}

extension Request {
    func report(_ error: any Error, status: HTTPResponseStatus) {
        guard let reporting = application.errorReporting else { return }
        let route = route.map { "/" + $0.path.map(\.description).joined(separator: "/") } ?? "(no route)", errorType = String(reflecting: type(of: error))
        let report = ErrorReport(
            environment: application.environment.name, version: application.appConfig.serviceVersion, occurredAt: Date(), requestId: requestID, method: method.rawValue,
            route: route, status: status.code, errorType: errorType, suppressed: 0,
            text: "Kashir Words API (\(application.environment.name)): \(status.code) \(method.rawValue) \(route), \(errorType), request \(requestID)"
        )
        let logger = logger
        Task { await reporting.report(report, logger: logger) }
    }
}
