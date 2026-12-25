import XCTest
@testable import KashirWords

/// Checkpoint I-4: offline lessons against a real Kashir Words API. Runs only when asked, against a
/// throwaway database:
///
///     TEST_RUNNER_KW_CHECKPOINT_API=http://localhost:18080/v1 xcodebuild test -only-testing:KashirWordsTests/ProgressSyncCheckpointTests …
///
/// Nothing here is mocked except the network failures, which cut a real connection off before the
/// request leaves or after the server has answered.
@MainActor
final class ProgressSyncCheckpointTests: XCTestCase {
    private var api: URL!
    private var content: LearningContent!
    private var keychain: KeychainCredentialStore!
    private let network = CutOffTransport()

    override func setUp() async throws {
        guard let address = ProcessInfo.processInfo.environment["KW_CHECKPOINT_API"], let url = URL(string: address) else {
            throw XCTSkip("Set TEST_RUNNER_KW_CHECKPOINT_API to run checkpoint I-4 against a real backend")
        }
        api = url
        content = try LegacyContentSource().load(bundle: .main)
        keychain = KeychainCredentialStore(service: "com.KashmiriWords.checkpoint.\(UUID().uuidString)")
    }

    override func tearDown() async throws { keychain?.delete() }

    func testOfflineLessonsSyncOnceWhateverHappensToTheConnection() async throws {
        let store = try newStore()
        let sync = service(store)
        var earned = 0

        // Offline: a week of lessons, a replay, mistakes, a review, and reading mode.
        await network.set(.offline)
        let lessons = content.allLessons
        for (index, lesson) in lessons.prefix(4).enumerated() {
            let day = Date().addingTimeInterval(Double(index - 5) * 86_400)
            earned += try play(lesson, in: store, wrong: index == 1 ? 1 : 0, review: index == 2, at: day)
        }
        try store.setMode(.reader)
        let replay = try play(lessons[0], in: store, wrong: 0, review: false, at: Date().addingTimeInterval(-3_600))
        XCTAssertEqual(replay, content.economy.reviewBonus, "a replay a week later earns the review bonus only")
        earned += replay
        guard case .failed = await sync.sync() else { return XCTFail("offline") }
        XCTAssertEqual(store.profile.xp, earned)
        let waiting = try store.queuedEventCount

        // Connected, but every kind of answer is lost once.
        for cut in ["installations", "progress/sync", "progress/sync"] {
            await network.set(.loseAnswer(to: cut))
            guard case .failed = await sync.sync() else { return XCTFail("the answer to \(cut) was lost") }
        }
        XCTAssertEqual(try store.queuedEventCount, waiting)
        await network.set(.connected)
        let sent = await sync.sync()
        XCTAssertEqual(sent, .synced(events: waiting))
        XCTAssertEqual(store.profile.xp, earned, "the server's total is what the learner saw offline")
        let bodies = await network.syncBodies
        XCTAssertEqual(bodies.count, 3)
        XCTAssertEqual(Set(bodies).count, 1, "resent byte for byte")

        // The server's own answer to a deliberate resend, twice at the same moment.
        let client = APIClient(baseURL: api)
        let events = MockProgressServer.events(bodies[0]).map { QueuedEvent(id: UUID(uuidString: $0["eventId"] as! String)!, xp: 0, body: try! JSONSerialization.data(withJSONObject: $0)) }
        let token = try XCTUnwrap(keychain.load()).tokens.accessToken
        async let first = client.syncProgress(events, accessToken: token)
        async let second = client.syncProgress(events, accessToken: token)
        for response in try await [first, second] {
            XCTAssertEqual(Set(response.results.map(\.status)), [.duplicate])
            XCTAssertEqual(response.snapshot.totalXp, earned)
        }

        // The same play-through reported under new event IDs.
        let renamed = try events.map { event in
            var object = try JSONSerialization.jsonObject(with: event.body) as! [String: Any]
            let id = UUID()
            object["eventId"] = id.uuidString.lowercased()
            return QueuedEvent(id: id, xp: 0, body: try JSONSerialization.data(withJSONObject: object))
        }
        let repeated = try await client.syncProgress(renamed, accessToken: token)
        XCTAssertEqual(repeated.snapshot.totalXp, earned)
        XCTAssertEqual(repeated.results.compactMap(\.xpAwarded).reduce(0, +), 0)
        XCTAssertTrue(repeated.results.contains { $0.reason == "already_recorded" })

        // Relaunch-like: a new service, refreshed tokens after a lost answer, more lessons.
        await network.set(.loseAnswer(to: "auth/refresh"))
        let later = service(store, now: { Date().addingTimeInterval(3_600) })
        earned += try play(lessons[4], in: store, wrong: 0, review: false, at: Date())
        guard case .failed = await later.sync() else { return XCTFail("the refresh was lost") }
        await network.set(.connected)
        guard case .synced = await later.sync() else { return XCTFail("refreshed") }
        XCTAssertEqual(store.profile.xp, earned)
        XCTAssertEqual(store.profile.lessonsCompleted, 5)
        let refused = await network.refusals
        XCTAssertEqual(refused, [], "the server accepted every event as valid")
        print("I-4 installation \(try XCTUnwrap(keychain.load()).installationId.uuidString.lowercased()) xp \(earned)")
    }

    func testProgressFromBeforeSyncMovesOverAndSurvivesALostInstallation() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("i4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        // A V2 profile with legacy keys, as the released app wrote it.
        try Data(#"{"mode":"picture","xp":95,"nickname":"","lessonStats":{"vegetables-1":{"stars":2,"bestAccuracy":0.67,"xpAwarded":95,"completedAt":"2026-12-10T09:00:00Z"}}}"#.utf8)
            .write(to: file.appendingPathComponent(LegacyProfileFile.filename))
        let store = try newStore(legacy: LegacyProfileFile(directory: file))
        let sync = service(store)
        guard case .synced(1) = await sync.sync() else { return XCTFail("imported") }
        XCTAssertEqual(store.profile.xp, 95)
        let lesson = try XCTUnwrap(content.allLessons.first { $0.legacyKey == "vegetables-1" })
        XCTAssertEqual(store.profile.lessonStats[lesson.id]?.stars, 2)

        let more = try play(content.allLessons[3], in: store, wrong: 0, review: false, at: Date())
        keychain.delete()
        guard case .synced = await sync.sync() else { return XCTFail("moved") }
        XCTAssertEqual(store.profile.xp, 95 + more)
        XCTAssertEqual(store.profile.lessonsCompleted, 2)
        let refused = await network.refusals
        XCTAssertEqual(refused, [])
        print("I-4 installation \(try XCTUnwrap(keychain.load()).installationId.uuidString.lowercased()) xp \(95 + more)")
    }

    // MARK: Helpers

    private func newStore(legacy: LegacyProfileFile? = nil) throws -> SwiftDataProgressRepository {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("i4-\(UUID().uuidString).store")
        return try SwiftDataProgressRepository(storeURL: url, legacyProfile: legacy, knownLessons: Set(content.allLessons.map(\.id)))
    }

    private func service(_ store: SwiftDataProgressRepository, now: @escaping @MainActor () -> Date = { Date() }) -> ProgressSyncService {
        ProgressSyncService(api: APIClient(baseURL: api, transport: network), store: store, credentials: keychain, appVersion: "2.0",
                            now: now, sleep: { _ in try await Task.sleep(for: .seconds(600)) })
    }

    private func play(_ lesson: CurriculumLesson, in store: SwiftDataProgressRepository, wrong: Int, review: Bool, at date: Date) throws -> Int {
        let answers = lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: $0 >= wrong, isReview: review && $0 == 1, exercise: .pictureRecognition) }
        return try store.recordSession(lessonId: lesson.id, answers: answers, economy: content.economy(for: lesson.id), now: date).xpEarned
    }
}

/// Test double: the real network with failures switched on. Everything that gets through is real.
private actor CutOffTransport: HTTPTransport {
    enum State: Equatable { case connected, offline, loseAnswer(to: String) }
    private let real = URLSessionTransport()
    private var state = State.connected
    private(set) var syncBodies: [Data] = []
    private(set) var refusals: [String] = []

    func set(_ state: State) { self.state = state }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let state = state
        if state == .offline { throw URLError(.notConnectedToInternet) }
        let sync = request.url!.path.hasSuffix("progress/sync")
        if sync { syncBodies.append(request.httpBody!) }
        let answer = try await real.send(request)
        if sync, let response = try? Contract.progressDecoder().decode(Contract.ProgressSyncResponse.self, from: answer.0) {
            refusals += response.results.compactMap(\.reason)
        }
        if case .loseAnswer(let path) = state, request.url!.path.hasSuffix(path) { throw URLError(.timedOut) }
        return answer
    }
}
