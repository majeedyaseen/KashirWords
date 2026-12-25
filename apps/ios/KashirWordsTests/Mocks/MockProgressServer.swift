import Foundation
@testable import KashirWords

/// TEST DOUBLE: an in-memory stand-in for the installation and progress endpoints, with the server's
/// once-only and XP rules (docs/API_CONTRACT.md §9). Never compiled into the app. The same behaviour
/// against the real backend is checked by `ProgressSyncCheckpointTests`.
final class MockProgressServer: HTTPTransport, @unchecked Sendable {
    enum Fault {
        /// The request never arrives.
        case offline
        /// The server does its work, but the answer is lost.
        case answerLost
        case status(Int, headers: [String: String] = [:])
    }

    struct Learner {
        var totalXp = 0
        var events: Set<String> = []
        var once: Set<String> = []
        var lessons: [String: (stars: Int, accuracy: Double, count: Int)] = [:]
    }

    private let lock = NSLock()
    private var faults: [String: [Fault]] = [:]
    private var accessTokens: [String: String] = [:]
    private var refreshTokens: [String: String] = [:]
    private var issued = 0
    private(set) var learners: [String: Learner] = [:]
    /// Registered IDs in order.
    private(set) var registrations: [String] = []
    /// Every request that reached the server or was cut off on the way.
    private(set) var requests: [(path: String, body: Data)] = []
    /// Called while a sync request is being answered.
    var duringSync: (@MainActor () -> Void)?
    /// A request that contains this event is refused as a whole.
    var unreadableEvent: String?
    var maximumEvents = 500

    func fail(_ path: String, _ next: Fault...) { lock.withLock { faults[path, default: []] += next } }
    func expireAccessTokens() { lock.withLock { accessTokens = [:] } }
    func forgetSessions() { lock.withLock { accessTokens = [:]; refreshTokens = [:] } }
    var syncBodies: [Data] { lock.withLock { requests.filter { $0.path == "progress/sync" }.map(\.body) } }
    func requestCount(_ path: String) -> Int { lock.withLock { requests.filter { $0.path == path }.count } }

    static func events(_ body: Data) -> [[String: Any]] {
        ((try? JSONSerialization.jsonObject(with: body)) as? [String: Any])?["events"] as? [[String: Any]] ?? []
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let path = request.url!.path.replacingOccurrences(of: "/v1/", with: "")
        let body = request.httpBody ?? Data()
        let fault: Fault? = lock.withLock {
            requests.append((path, body))
            guard var queue = faults[path], !queue.isEmpty else { return nil }
            defer { faults[path] = queue }
            return queue.removeFirst()
        }
        func answer(_ status: Int, _ json: Any = ["code": "error", "message": "mock"], _ headers: [String: String] = [:]) throws -> (Data, HTTPURLResponse) {
            (try JSONSerialization.data(withJSONObject: json), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
        }
        switch fault {
        case .offline?: throw URLError(.notConnectedToInternet)
        case .status(let status, let headers)?: return try answer(status, ["code": "error", "message": "mock"], headers)
        default: break
        }
        if path == "progress/sync" { await duringSync?() }
        let (status, json) = lock.withLock { handle(path, body, bearer: request.value(forHTTPHeaderField: "Authorization")) }
        if case .answerLost? = fault { throw URLError(.timedOut) }
        return try answer(status, json)
    }

    private func handle(_ path: String, _ body: Data, bearer: String?) -> (Int, Any) {
        let refused: (Int, Any) = (401, ["code": "unauthorized", "message": "mock"])
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        switch path {
        case "installations":
            let id = object["installationId"] as! String
            guard !registrations.contains(id) else { return (409, ["code": "conflict", "message": "mock"]) }
            registrations.append(id)
            learners[id] = Learner()
            return (201, tokens(for: id))
        case "auth/refresh":
            guard let id = refreshTokens[object["refreshToken"] as! String] else { return refused }
            return (200, tokens(for: id))
        case "progress/sync":
            guard let id = bearer.flatMap({ accessTokens[$0.replacingOccurrences(of: "Bearer ", with: "")] }) else { return refused }
            let events = Self.events(body)
            guard events.count <= maximumEvents else { return (413, ["code": "payload_too_large", "message": "mock"]) }
            guard !events.contains(where: { $0["eventId"] as? String == unreadableEvent }) else { return (422, ["code": "validation_failed", "message": "mock"]) }
            var learner = learners[id]!
            let results = events.map { Self.apply($0, to: &learner) }
            learners[id] = learner
            return (200, ["results": results, "snapshot": [
                "totalXp": learner.totalXp, "currentStreakDays": 0, "lastActiveDate": NSNull(), "achievementKeys": [String](), "lastEventReceivedAt": "2026-12-25T10:00:00Z",
                "lessons": learner.lessons.map { ["lessonId": $0, "bestStars": $1.stars, "bestAccuracy": $1.accuracy, "completedCount": $1.count, "lastCompletedAt": "2026-12-25T10:00:00.250Z"] as [String: Any] }
            ] as [String: Any]])
        default: return (404, ["code": "not_found", "message": "mock"])
        }
    }

    private func tokens(for id: String) -> [String: Any] {
        issued += 1
        accessTokens["access-\(issued)"] = id
        refreshTokens["refresh-\(issued)"] = id
        return ["accessToken": "access-\(issued)", "accessTokenExpiresAt": Date().addingTimeInterval(900).formatted(.iso8601),
                "refreshToken": "refresh-\(issued)", "refreshTokenExpiresAt": Date().addingTimeInterval(34_560_000).formatted(.iso8601)]
    }

    /// 10 XP a right answer, 15 for a perfect lesson, nothing for a replay, 5 for a review.
    private static func apply(_ event: [String: Any], to learner: inout Learner) -> [String: Any] {
        let id = event["eventId"] as! String, type = event["type"] as! String, payload = event["payload"] as! [String: Any]
        guard learner.events.insert(id).inserted else { return ["eventId": id, "status": "duplicate"] }
        let once: String? = switch type {
        case "lessonCompleted": "\(type):\(payload["lessonAttemptId"]!)"
        case "reviewCompleted": "\(type):\(payload["reviewSessionId"]!)"
        case "legacyProgressImported": type
        default: nil
        }
        if let once, !learner.once.insert(once).inserted {
            return ["eventId": id, "status": "rejected", "reason": type == "legacyProgressImported" ? "already_imported" : "already_recorded"]
        }
        var xp = 0
        switch type {
        case "lessonCompleted":
            let lesson = event["lessonId"] as! String, total = payload["questionCount"] as! Int, right = payload["correctCount"] as! Int
            var stat = learner.lessons[lesson] ?? (0, 0, 0)
            if stat.count == 0 { xp = right * 10 + (total > 0 && right == total ? 15 : 0) }
            let accuracy = total == 0 ? 1 : Double(right) / Double(total)
            stat = (max(stat.stars, accuracy == 1 ? 3 : 1), max(stat.accuracy, accuracy), stat.count + 1)
            learner.lessons[lesson] = stat
        case "reviewCompleted": xp = 5
        case "legacyProgressImported":
            xp = payload["totalXp"] as! Int
            for lesson in payload["lessons"] as! [[String: Any]] where lesson["completedAt"] != nil {
                learner.lessons[lesson["lessonId"] as! String] = (lesson["stars"] as! Int, lesson["bestAccuracy"] as! Double, max(lesson["attempts"] as! Int, 1))
            }
        default: break
        }
        learner.totalXp += xp
        return ["eventId": id, "status": "accepted", "xpAwarded": xp]
    }
}

/// Test double: credentials kept in memory, with a lock that behaves like a locked Keychain.
final class MemoryCredentials: CredentialStoring, @unchecked Sendable {
    struct Locked: Error {}
    var stored: InstallationCredentials?
    var locked = false
    func load() throws -> InstallationCredentials? { if locked { throw Locked() }; return stored }
    func save(_ credentials: InstallationCredentials) throws { if locked { throw Locked() }; stored = credentials }
}
