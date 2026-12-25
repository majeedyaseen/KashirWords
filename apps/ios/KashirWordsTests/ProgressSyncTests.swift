import SwiftData
import XCTest
@testable import KashirWords

/// Offline progress sync (iOS M6): the event queue, idempotent sending, retries and reconciliation.
@MainActor
final class ProgressSyncTests: XCTestCase {
    private var content: LearningContent!
    private var store: SwiftDataProgressRepository!
    private var server: MockProgressServer!
    private var credentials: MemoryCredentials!
    private var clock = Date(timeIntervalSince1970: 1_798_190_000)
    private var pauses: [TimeInterval] = []

    override func setUp() async throws {
        content = try LegacyContentSource().load(bundle: .main)
        store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        server = MockProgressServer()
        credentials = MemoryCredentials()
        clock = Date()
        pauses = []
    }

    // MARK: Queue

    func testAFinishedLessonQueuesContractEventsWithoutPersonalData() throws {
        try store.setNickname("Zooni")
        try store.setMode(.reader)
        try store.setDailyGoal(20)
        let everything = FeatureFlags(streaks: true, badges: true, dailyGoal: true)
        let lesson = content.allLessons[0]
        let answers = lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: true, isReview: $0 < 2, exercise: .pictureRecognition) }
        let outcome = try store.recordSession(lessonId: lesson.id, answers: answers, economy: content.economy, features: everything, contentVersion: 7)
        XCTAssertFalse(outcome.newAchievements.isEmpty)

        let events = try queued()
        let types = events.map { $0["type"] as! String }
        XCTAssertEqual(types, Array(repeating: "exerciseAnswered", count: answers.count) + ["lessonCompleted", "reviewCompleted"]
            + outcome.newAchievements.map { _ in "achievementUnlocked" } + ["dailyGoalMet"])
        for event in events {
            try assertMatchesSchema(event)
            XCTAssertEqual(event["contentVersion"] as? Int, 7)
        }
        XCTAssertEqual(Set(events.map { $0["eventId"] as! String }).count, events.count)
        let review = events[types.firstIndex(of: "reviewCompleted")!]["payload"] as! [String: Any]
        XCTAssertEqual(review["questionCount"] as? Int, 2)
        XCTAssertEqual(try store.oldestEvents(limit: 500, maxBytes: .max).reduce(0) { $0 + $1.xp }, outcome.xpEarned)

        let text = try store.oldestEvents(limit: 500, maxBytes: .max).map { String(decoding: $0.body, as: UTF8.self) }.joined()
        for personal in ["Zooni", "nickname", "avatar", store.profile.avatarId] { XCTAssertFalse(text.contains(personal), personal) }
    }

    func testEventsSurviveARelaunchAndAreSavedWithTheProgress() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("queue-\(UUID().uuidString).store")
        var first: SwiftDataProgressRepository? = try SwiftDataProgressRepository(storeURL: url, legacyProfile: nil)
        let lesson = content.allLessons[0]
        try first!.recordSession(lessonId: lesson.id, answers: right(lesson), economy: content.economy)
        let before = try first!.oldestEvents(limit: 500, maxBytes: .max)
        first = nil
        let reopened = try SwiftDataProgressRepository(storeURL: url, legacyProfile: nil)
        XCTAssertFalse(before.isEmpty)
        XCTAssertEqual(try reopened.oldestEvents(limit: 500, maxBytes: .max), before, "byte for byte, in the same order")
    }

    func testAnM5StoreIsMigratedAndItsProgressReportedOnce() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("m5-\(UUID().uuidString).store")
        let done = content.allLessons[0].id, unknown = UUID()
        do {
            let schema = Schema(versionedSchema: ProgressSchemaV1.self)
            let context = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)]))
            let learner = LearnerRecord()
            learner.xp = 95
            learner.nickname = "Zooni"
            context.insert(learner)
            for id in [done, unknown] {
                context.insert(LessonProgressRecord(lessonId: id, stars: 2, bestAccuracy: 0.8, xpAwarded: 95, completedAt: clock.addingTimeInterval(-86_400), attempts: 1))
            }
            context.insert(LessonProgressRecord(lessonId: content.allLessons[1].id, stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil, attempts: 0))
            try context.save()
        }
        let known = Set(content.allLessons.map(\.id))
        for _ in 0..<2 {
            let migrated = try SwiftDataProgressRepository(storeURL: url, legacyProfile: nil, knownLessons: known)
            XCTAssertEqual(migrated.profile.xp, 95)
            XCTAssertEqual(migrated.profile.nickname, "Zooni")
            XCTAssertEqual(migrated.profile.lessonStats.count, 3, "nothing is lost on the device")
            store = migrated
            let events = try queued()
            XCTAssertEqual(events.count, 1, "once, not on every launch")
            try assertMatchesSchema(events[0])
            let payload = events[0]["payload"] as! [String: Any]
            XCTAssertEqual(payload["totalXp"] as? Int, 95)
            XCTAssertEqual((payload["lessons"] as! [[String: Any]]).map { $0["lessonId"] as! String }, [done.uuidString.lowercased()],
                           "one lesson the server does not know would make it refuse everything")
        }
    }

    func testANewLearnerHasNothingToReport() async throws {
        XCTAssertEqual(try store.queuedEventCount, 0)
        let result = await service().sync()
        XCTAssertEqual(result, .nothingToSend)
        XCTAssertTrue(server.requests.isEmpty, "no installation is registered before there is progress")
    }

    func testTheLocalDateIsGregorianInTheLearnersTimeZone() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        let lateEvening = Date(timeIntervalSince1970: 1_798_137_000) // 2026-12-24T18:30:00Z
        XCTAssertEqual(DayStamp.key(lateEvening, calendar: buddhist), "2026-12-25")
    }

    // MARK: Sending

    func testOfflineLessonsAreSentOnceAndTheTotalsAgree() async throws {
        let sync = service()
        server.fail("installations", .offline)
        let earned = try play(0) + play(1) + play(0)
        guard case .failed("no connection", _) = await sync.sync() else { return XCTFail("offline") }
        XCTAssertEqual(store.profile.xp, earned, "learning goes on")
        let count = try store.queuedEventCount

        let sent = await sync.sync()
        XCTAssertEqual(sent, .synced(events: count))
        XCTAssertEqual(try store.queuedEventCount, 0)
        XCTAssertEqual(learner.totalXp, earned)
        XCTAssertEqual(store.profile.xp, earned)
        let again = await sync.sync()
        XCTAssertEqual(again, .nothingToSend)
    }

    func testALostAnswerIsResentUnchangedAndNeverCountsTwice() async throws {
        let sync = service()
        let earned = try play(0) + play(1)
        server.fail("progress/sync", .answerLost, .answerLost)
        for _ in 0..<2 {
            guard case .failed = await sync.sync() else { return XCTFail("the answer was lost") }
            XCTAssertEqual(learner.totalXp, earned, "the server already counted it")
            XCTAssertGreaterThan(try store.queuedEventCount, 0)
        }
        // More learning while the answer is missing.
        let more = try play(2)
        guard case .synced = await sync.sync() else { return XCTFail("sent") }
        XCTAssertEqual(server.syncBodies[0], server.syncBodies[1], "the repeat is identical")
        XCTAssertEqual(learner.totalXp, earned + more)
        XCTAssertEqual(store.profile.xp, earned + more)
        XCTAssertEqual(server.registrations.count, 1)
    }

    func testLearningDuringASyncIsKeptAndSentToo() async throws {
        let first = try play(0)
        let second = Locked(0)
        server.duringSync = { @MainActor [unowned self] in
            if second.value == 0 { second.value = (try? play(1)) ?? -1 }
        }
        guard case .synced = await service().sync() else { return XCTFail("sent") }
        XCTAssertGreaterThan(second.value, 0)
        XCTAssertEqual(store.profile.xp, first + second.value)
        XCTAssertEqual(learner.totalXp, first + second.value)
        XCTAssertEqual(try store.queuedEventCount, 0)
    }

    func testLongQueuesGoOutInOrderInSeveralRequests() async throws {
        for index in 0..<4 { _ = try play(index) }
        let expected = try queued().map { $0["eventId"] as! String }
        guard case .synced(let sent) = await service(batchLimit: 7).sync() else { return XCTFail("sent") }
        XCTAssertEqual(sent, expected.count)
        XCTAssertEqual(server.syncBodies.flatMap(MockProgressServer.events).map { $0["eventId"] as! String }, expected)
        XCTAssertTrue(server.syncBodies.allSatisfy { MockProgressServer.events($0).count <= 7 })
        XCTAssertEqual(try store.oldestEvents(limit: 5, maxBytes: 1).count, 0)
        _ = try play(5)
        XCTAssertEqual(try store.oldestEvents(limit: 5, maxBytes: 1).count, 1, "one event always fits")
    }

    func testOneUnreadableEventDoesNotBlockTheOthers() async throws {
        _ = try play(0)
        let total = try queued().count
        server.unreadableEvent = try queued()[1]["eventId"] as? String
        server.maximumEvents = 3
        guard case .synced(let sent) = await service().sync() else { return XCTFail("sent") }
        XCTAssertEqual(sent, total - 1)
        XCTAssertEqual(try store.queuedEventCount, 0)
        XCTAssertEqual(learner.totalXp, store.profile.xp)
    }

    func testAnAnswerWithoutResultsStopsInsteadOfLooping() async throws {
        _ = try play(0)
        let api = APIClient(baseURL: base, transport: EmptyAnswers(inner: server))
        let sync = ProgressSyncService(api: api, store: store, credentials: credentials, appVersion: "2.0", sleep: { _ in try await Task.sleep(for: .seconds(600)) })
        guard case .failed("unreadable answer", _) = await sync.sync() else { return XCTFail("stopped") }
        XCTAssertGreaterThan(try store.queuedEventCount, 0)
    }

    // MARK: Retries

    func testPausesGrowRespectRetryAfterAndHoldBackTriggers() async throws {
        _ = try play(0)
        let sync = service()
        server.fail("progress/sync", .status(503), .status(500), .status(502), .status(429, headers: ["Retry-After": "120"]))
        for expected in [5.0, 10, 20, 120] {
            guard case .failed(_, let pause) = await sync.sync() else { return XCTFail("failed") }
            XCTAssertEqual(pause, expected)
        }
        let requests = server.requests.count
        clock += 119
        sync.syncIfDue()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(server.requests.count, requests, "a new lesson does not shorten the pause")
        clock += 2
        sync.syncIfDue()
        try await waitUntil { (try? self.store.queuedEventCount) == 0 }
        XCTAssertEqual(learner.totalXp, store.profile.xp)

        let backoff = SyncBackoff(chance: { 1 })
        XCTAssertEqual(backoff.pause(failures: 40, after: APIError.http(status: 503, body: nil)), 900)
        XCTAssertEqual(backoff.pause(failures: 40, after: APIError.transport("offline")), 60)
        XCTAssertEqual(SyncBackoff(chance: { 0 }).pause(failures: 1, after: APIError.http(status: 500, body: nil)), 2.5)
    }

    func testAFailedSyncRepeatsItself() async throws {
        _ = try play(0)
        server.fail("progress/sync", .offline, .status(503))
        let sync = ProgressSyncService(api: APIClient(baseURL: base, transport: server), store: store, credentials: credentials, appVersion: "2.0", sleep: { _ in })
        await sync.sync()
        try await waitUntil { (try? self.store.queuedEventCount) == 0 }
        XCTAssertEqual(server.requestCount("progress/sync"), 3)
    }

    // MARK: Identity

    func testExpiredTokensAreRefreshed() async throws {
        let sync = service()
        _ = try play(0)
        await sync.sync()
        _ = try play(1)
        server.expireAccessTokens()                     // 401 on sync
        server.fail("auth/refresh", .answerLost)        // and the first refresh answer is lost
        guard case .failed = await sync.sync() else { return XCTFail("no tokens yet") }
        guard case .synced = await sync.sync() else { return XCTFail("refreshed") }
        clock += 3_600                                  // expired by the clock: refreshed before asking
        _ = try play(2)
        let syncs = server.requestCount("progress/sync")
        guard case .synced = await sync.sync() else { return XCTFail("refreshed") }
        XCTAssertEqual(server.requestCount("progress/sync"), syncs + 1)
        XCTAssertEqual(server.registrations.count, 1)
        XCTAssertEqual(learner.totalXp, store.profile.xp)
    }

    func testALostRegistrationAnswerStartsOverWithANewID() async throws {
        let earned = try play(0)
        server.fail("installations", .answerLost)
        let sync = service()
        guard case .failed = await sync.sync() else { return XCTFail("lost") }
        XCTAssertNil(credentials.stored)
        guard case .synced = await sync.sync() else { return XCTFail("sent") }
        XCTAssertEqual(Set(server.registrations).count, 2)
        XCTAssertEqual(learner.totalXp, earned)
        XCTAssertEqual(try store.queuedEventCount, 0)
    }

    func testLosingTheInstallationCarriesTheProgressToANewOne() async throws {
        let sync = service()
        let earned = try play(0) + play(1)
        await sync.sync()
        // The server counted this lesson too, but the answer was lost and then so was the session.
        let more = try play(2)
        server.fail("progress/sync", .answerLost)
        await sync.sync()
        server.forgetSessions()
        guard case .synced = await sync.sync() else { return XCTFail("moved") }
        XCTAssertEqual(server.registrations.count, 2)
        XCTAssertEqual(learner.totalXp, earned + more, "the new installation holds everything, once")
        XCTAssertEqual(store.profile.xp, earned + more)
        XCTAssertEqual(learner.lessons.count, 3)
        XCTAssertEqual(try play(0), 0, "still a replay")
        await sync.sync()
        XCTAssertEqual(learner.totalXp, earned + more)
    }

    func testTokensLeftFromADeletedAppAreNotUsed() async throws {
        _ = try play(0)
        await service().sync()
        // Deleting the app removes its progress but not the Keychain.
        store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        let earned = try play(1)
        await service().sync()
        XCTAssertEqual(server.registrations.count, 2)
        XCTAssertEqual(store.profile.xp, earned, "a deleted app does not come back")
        XCTAssertEqual(store.profile.lessonsCompleted, 1)
    }

    func testALockedKeychainIsNotANewInstallation() async throws {
        let sync = service()
        _ = try play(0)
        await sync.sync()
        _ = try play(1)
        credentials.locked = true
        guard case .failed = await sync.sync() else { return XCTFail("locked") }
        credentials.locked = false
        guard case .synced = await sync.sync() else { return XCTFail("sent") }
        XCTAssertEqual(server.registrations.count, 1)
    }

    func testTheKeychainKeepsCredentialsOnThisDeviceOnly() throws {
        let keychain = KeychainCredentialStore(service: "com.KashmiriWords.tests.\(UUID().uuidString)")
        defer { keychain.delete() }
        XCTAssertNil(try keychain.load())
        let tokens = Contract.TokenPair(accessToken: "a", accessTokenExpiresAt: clock, refreshToken: "r", refreshTokenExpiresAt: clock)
        for id in [UUID(), UUID()] {
            let value = InstallationCredentials(installationId: id, tokens: tokens)
            try keychain.save(value)
            XCTAssertEqual(try keychain.load(), value)
        }
        var found: CFTypeRef?
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: keychain.service, kSecReturnAttributes: true]
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &found), errSecSuccess)
        let attributes = try XCTUnwrap(found as? [CFString: Any])
        XCTAssertEqual(attributes[kSecAttrAccessible] as? String, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        XCTAssertEqual(attributes[kSecAttrSynchronizable] as? Bool ?? false, false)
    }

    // MARK: Reconciliation

    func testTheServersTotalPlusWaitingXPIsShown() throws {
        let lesson = UUID(), other = UUID()
        var profile = LearnerProfile.empty
        profile.xp = 40
        profile.lessonStats[lesson] = LessonStat(stars: 3, bestAccuracy: 1, xpAwarded: 40, completedAt: clock, attempts: 4)
        profile.achievementIds = ["mine"]
        let snapshot = Contract.ProgressSnapshot(
            totalXp: 100, currentStreakDays: 4, lastActiveDate: "2026-12-25",
            lessons: [.init(lessonId: lesson, bestStars: 2, bestAccuracy: 0.8, completedCount: 2, lastCompletedAt: clock.addingTimeInterval(-60)),
                      .init(lessonId: other, bestStars: 1, bestAccuracy: 0.5, completedCount: 1, lastCompletedAt: clock)],
            achievementKeys: ["mine", "theirs"], lastEventReceivedAt: nil)
        var busy = profile
        ProgressReconciler.apply(snapshot, to: &busy, waitingXP: 25, nothingWaiting: false)
        XCTAssertEqual(busy.xp, 125)
        XCTAssertEqual(busy.streakCount, 0, "the server's streak is not complete yet")
        ProgressReconciler.apply(snapshot, to: &profile, waitingXP: 0, nothingWaiting: true)
        XCTAssertEqual(profile.xp, 100)
        XCTAssertEqual(profile.lessonStats[lesson], LessonStat(stars: 3, bestAccuracy: 1, xpAwarded: 40, completedAt: clock, attempts: 4))
        XCTAssertEqual(profile.lessonStats[other]?.stars, 1)
        XCTAssertEqual(profile.achievementIds, ["mine", "theirs"])
        XCTAssertEqual(profile.streakCount, 4)
    }

    func testTheContractExamplesDecode() throws {
        let response = try Contract.progressDecoder().decode(Contract.ProgressSyncResponse.self, from: example("ProgressSyncResponse--mixed"))
        XCTAssertEqual(response.results.map(\.status.rawValue), ["accepted", "accepted", "duplicate", "accepted", "accepted", "rejected"])
        XCTAssertEqual(response.snapshot.totalXp, 100)
        for name in ["ProgressSnapshot--after-sync"] {
            _ = try Contract.progressDecoder().decode(Contract.ProgressSnapshot.self, from: example(name))
        }
        let registration = try JSONDecoder().decode(Contract.InstallationRegistration.self, from: example("InstallationRegistration--ios"))
        XCTAssertEqual(registration.platform, "ios")
        // The schema check used above accepts what the contract calls valid.
        for event in MockProgressServer.events(try example("ProgressSyncRequest--all-event-types")) { try assertMatchesSchema(event) }
    }

    // MARK: Wiring

    func testSyncAndServedContentFollowTheBuildSettings() {
        let debug = AppConfiguration.bundled()
        XCTAssertTrue(debug.sendsProgress)
        XCTAssertFalse(debug.usesServedContent, "the app keeps its bundled lessons until the owner decides otherwise")
        for value in ["", "NO", "$(KW_PROGRESS_SYNC)"] {
            XCTAssertFalse(AppConfiguration(infoDictionary: [AppConfiguration.progressSyncKey: value]).sendsProgress)
        }
        let live = AppContainer.live()
        XCTAssertNil(live.contentSync)
        XCTAssertTrue(live.content is BundledContentRepository)
        XCTAssertNotNil(live.makeProgressSync)
    }

    func testTheSessionSyncsAfterALessonAndShowsTheResult() async throws {
        let sync = service()
        let session = LearningSession(content: content, store: store, entitlements: ConfigEntitlementService(),
                                      assets: BundleAssetLocator(content: content), cues: CueRecorder(), progressSync: sync)
        let lesson = content.allLessons[0]
        let outcome = try XCTUnwrap(session.record(lessonId: lesson.id, answers: right(lesson)))
        try await waitUntil { (try? self.store.queuedEventCount) == 0 }
        XCTAssertEqual(session.profile, store.profile)
        XCTAssertEqual(session.profile.xp, outcome.xpEarned)
        XCTAssertEqual(learner.totalXp, outcome.xpEarned)
    }

    // MARK: Helpers

    private let base = URL(string: "https://example.test/v1")!

    private var learner: MockProgressServer.Learner { server.learners[server.registrations.last ?? ""] ?? .init() }

    /// Pauses never end on their own here; tests move `clock`.
    private func service(batchLimit: Int = 200) -> ProgressSyncService {
        ProgressSyncService(api: APIClient(baseURL: base, transport: server), store: store, credentials: credentials, appVersion: "2.0",
                            backoff: SyncBackoff(chance: { 1 }), batchLimit: batchLimit, now: { [weak self] in self?.clock ?? Date() },
                            sleep: { _ in try await Task.sleep(for: .seconds(600)) })
    }

    private func right(_ lesson: CurriculumLesson) -> [LessonAnswer] {
        lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true, exercise: .pictureRecognition) }
    }

    private func play(_ index: Int) throws -> Int {
        let lesson = content.allLessons[index]
        return try store.recordSession(lessonId: lesson.id, answers: right(lesson), economy: content.economy).xpEarned
    }

    private func queued() throws -> [[String: Any]] {
        try store.oldestEvents(limit: 500, maxBytes: .max).map { try XCTUnwrap(JSONSerialization.jsonObject(with: $0.body) as? [String: Any]) }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(condition(), "did not happen in time")
    }

    private static let contracts = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("contracts", isDirectory: true)

    private func example(_ name: String) throws -> Data {
        try Data(contentsOf: Self.contracts.appendingPathComponent("examples/\(name).json"))
    }

    /// The parts of JSON Schema that the progress payload schemas use to accept or refuse fields.
    private func assertMatchesSchema(_ event: [String: Any], line: UInt = #line) throws {
        let type = try XCTUnwrap(event["type"] as? String)
        let data = try Data(contentsOf: Self.contracts.appendingPathComponent("schemas/progress-\(type).v1.schema.json"))
        let schema = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["eventId", "occurredAt", "payloadVersion", "contentVersion"] { XCTAssertNotNil(event[key], key, line: line) }
        check(try XCTUnwrap(event["payload"]), schema, type, line: line)
    }

    private func check(_ value: Any, _ schema: [String: Any], _ path: String, line: UInt) {
        let types = (schema["type"] as? [String]) ?? [schema["type"] as? String].compactMap(\.self)
        let number = value as? NSNumber
        let isBool = number.map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
        let fits = types.isEmpty || types.contains { type in
            switch type {
            case "object": value is [String: Any]
            case "array": value is [Any]
            case "string": value is String
            case "boolean": isBool
            case "integer": !isBool && number.map { $0.doubleValue == $0.doubleValue.rounded() } ?? false
            case "number": !isBool && number != nil
            case "null": value is NSNull
            default: false
            }
        }
        XCTAssertTrue(fits, "\(path): \(value) is not \(types)", line: line)
        if let allowed = schema["enum"] as? [String] { XCTAssertTrue(allowed.contains(value as? String ?? ""), "\(path): \(value)", line: line) }
        if let number, !isBool {
            if let least = schema["minimum"] as? Double { XCTAssertGreaterThanOrEqual(number.doubleValue, least, path, line: line) }
            if let most = schema["maximum"] as? Double { XCTAssertLessThanOrEqual(number.doubleValue, most, path, line: line) }
        }
        if let text = value as? String {
            switch schema["format"] as? String {
            case "uuid": XCTAssertNotNil(UUID(uuidString: text), "\(path): \(text)", line: line)
            case "date": XCTAssertNotNil(text.wholeMatch(of: /\d{4}-\d{2}-\d{2}/), "\(path): \(text)", line: line)
            case "date-time": XCTAssertNotNil(text.wholeMatch(of: /\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z/), "\(path): \(text)", line: line)
            default: break
            }
        }
        if let object = value as? [String: Any], let properties = schema["properties"] as? [String: [String: Any]] {
            for key in schema["required"] as? [String] ?? [] { XCTAssertNotNil(object[key], "\(path).\(key) is missing", line: line) }
            for (key, item) in object {
                guard let property = properties[key] else { XCTFail("\(path).\(key) is not in the contract", line: line); continue }
                check(item, property, "\(path).\(key)", line: line)
            }
        }
        if let list = value as? [Any], let items = schema["items"] as? [String: Any] {
            for item in list { check(item, items, "\(path)[]", line: line) }
        }
    }
}

/// A value shared with a `@Sendable` closure in a test.
private final class Locked<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

/// Test double: answers every sync without results.
private struct EmptyAnswers: HTTPTransport {
    let inner: MockProgressServer
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await inner.send(request)
        guard request.url!.path.hasSuffix("sync") else { return (data, response) }
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object["results"] = [Any]()
        return (try JSONSerialization.data(withJSONObject: object), response)
    }
}
