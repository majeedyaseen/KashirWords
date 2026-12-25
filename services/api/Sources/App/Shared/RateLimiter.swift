import Vapor

/// Limits of docs/API_CONTRACT.md §10.
struct RateLimits: Sendable, Equatable {
    struct Rule: Sendable, Equatable {
        var limit: Int
        var windowSeconds: Int = 60
    }

    var loginPerEmailAndIP = Rule(limit: 5)
    var loginPerIP = Rule(limit: 20)
    var refreshPerFamily = Rule(limit: 30)
    var passwordChangePerUser = Rule(limit: 5)
    var registrationPerIP = Rule(limit: 10, windowSeconds: 3600)
    var syncPerInstallation = Rule(limit: 60)
}

/// Fixed-window counters in this process's memory. Each API instance counts separately, so with N
/// instances the effective limit is up to N times higher (docs/SECURITY.md).
actor RateLimiter {
    private struct Window { var start: Date; var count: Int; var length: Int }
    private var windows: [String: Window] = [:]
    private static let sweepThreshold = 10_000

    /// Counts one attempt; throws 429 with `Retry-After` when over the limit.
    func hit(_ key: String, _ rule: RateLimits.Rule, now: Date = Date()) throws {
        if windows.count > Self.sweepThreshold {
            windows = windows.filter { now.timeIntervalSince($0.value.start) < Double($0.value.length) }
        }
        var window = windows[key] ?? Window(start: now, count: 0, length: rule.windowSeconds)
        if now.timeIntervalSince(window.start) >= Double(rule.windowSeconds) {
            window = Window(start: now, count: 0, length: rule.windowSeconds)
        }
        window.count += 1
        windows[key] = window
        if window.count > rule.limit {
            AppMetrics.rateLimited(String(key.prefix { $0 != ":" }))
            let remaining = Double(rule.windowSeconds) - now.timeIntervalSince(window.start)
            throw APIError.rateLimited(retryAfter: max(1, Int(remaining.rounded(.up))))
        }
    }
}

extension Application {
    private struct RateLimiterKey: StorageKey { typealias Value = RateLimiter }

    var rateLimiter: RateLimiter {
        guard let limiter = storage[RateLimiterKey.self] else { fatalError("RateLimiter accessed before configure(_:) ran") }
        return limiter
    }

    func useRateLimiter() { storage[RateLimiterKey.self] = RateLimiter() }
}

extension Request {
    /// The caller's address for rate limiting.
    var clientAddress: String {
        if application.appConfig.trustProxyHeaders,
           let forwarded = headers[.xForwardedFor].last?.split(separator: ",").last?.trimmingCharacters(in: .whitespaces),
           !forwarded.isEmpty {
            return forwarded
        }
        return remoteAddress?.ipAddress ?? "unknown"
    }
}
