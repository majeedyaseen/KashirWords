import AVFoundation
import XCTest
@testable import KashirWords

/// XP, stars, badges, goals, streaks and the once-only rule (iOS M5).
@MainActor
final class RewardEngineTests: XCTestCase {
    private let economy = EconomyConfig(
        xpPerCorrect: 10,
        starThresholds: [StarThreshold(minimumAccuracy: 0, stars: 1), StarThreshold(minimumAccuracy: 0.6, stars: 2), StarThreshold(minimumAccuracy: 0.85, stars: 3)],
        dailyGoalOptions: [10, 20, 40], perfectLessonBonus: 15, reviewBonus: 5, replayXpScale: 0, explorerWordCount: 3, lessonMilestone: 2
    )
    private let everything = FeatureFlags(streaks: true, badges: true, dailyGoal: true)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()
    /// Noon in Srinagar.
    private func day(_ number: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: number, hour: hour))!
    }

    private func answers(_ right: Int, wrong: Int = 0, review: Int = 0) -> [LessonAnswer] {
        (0..<right).map { LessonAnswer(wordId: w("r\($0)"), correct: true, isReview: $0 < review) }
            + (0..<wrong).map { LessonAnswer(wordId: w("x\($0)"), correct: false) }
    }

    @discardableResult
    private func settle(_ profile: inout LearnerProfile, _ lesson: String, _ answers: [LessonAnswer], on date: Date? = nil,
                        economy custom: EconomyConfig? = nil, features: FeatureFlags? = nil) -> LessonOutcome {
        RewardEngine.settle(profile: &profile, lessonId: l(lesson), answers: answers, economy: custom ?? economy, features: features ?? everything,
                            totalLessons: 3, now: date ?? day(10), calendar: calendar)
    }

    // MARK: XP and stars

    func testXPIsExplainedLineByLine() {
        var profile = LearnerProfile.empty
        let outcome = settle(&profile, "one", answers(4, review: 2))
        XCTAssertEqual(outcome.xpLines, [.init(reason: .answers, amount: 40), .init(reason: .perfect, amount: 15), .init(reason: .review, amount: 5)])
        XCTAssertEqual(outcome.xpEarned, 60, "the review bonus is paid once, not per word, as on the server")
        XCTAssertEqual(profile.xp, 60)
        XCTAssertTrue(outcome.isPerfect)
    }

    func testStarsFollowTheConfiguredThresholds() {
        for (right, wrong, stars) in [(0, 5, 1), (3, 2, 2), (4, 1, 2), (9, 1, 3), (5, 0, 3)] {
            var profile = LearnerProfile.empty
            let outcome = settle(&profile, "one", answers(right, wrong: wrong))
            XCTAssertEqual(outcome.stars, stars, "\(right) right, \(wrong) wrong")
            XCTAssertEqual(outcome.isPerfect, wrong == 0)
        }
    }

    func testAWorseReplayNeverTakesStarsAway() {
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(5))
        settle(&profile, "one", answers(1, wrong: 4))
        XCTAssertEqual(profile.lessonStats[l("one")]?.stars, 3)
        XCTAssertEqual(profile.lessonStats[l("one")]?.bestAccuracy, 1)
        XCTAssertEqual(profile.lessonStats[l("one")]?.attempts, 2)
    }

    func testReplayXPUsesTheConfiguredScale() {
        var half = economy
        half.replayXpScale = 0.5
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(4), economy: half)
        let replay = settle(&profile, "one", answers(4), economy: half)
        XCTAssertTrue(replay.replayed)
        XCTAssertEqual(replay.xpEarned, 20 + 8, "the perfect bonus is scaled too, as on the server")
    }

    func testALessonThatOnlyIntroducesWordsHasNothingToLose() {
        var profile = LearnerProfile.empty
        let outcome = settle(&profile, "one", [])
        XCTAssertEqual(outcome.stars, 3)
        XCTAssertEqual(outcome.xpEarned, 0)
        XCTAssertFalse(outcome.isPerfect, "nothing was answered, so no bonus")
    }

    // MARK: Review

    func testRememberingADueWordOnAnotherDayEarnsTheReviewBonus() {
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(2), on: day(10))
        XCTAssertEqual(settle(&profile, "one", answers(2), on: day(10, hour: 18)).xpEarned, 0, "same day")
        XCTAssertEqual(settle(&profile, "one", answers(2), on: day(12)).xpLines, [.init(reason: .review, amount: 5)])
        XCTAssertEqual(settle(&profile, "one", answers(2), on: day(12, hour: 13)).xpEarned, 0, "no longer due")
    }

    func testALessonCannotBeRepeatedForPointsByMissingOnPurpose() {
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(2), on: day(10))
        for minute in 0..<6 {
            let miss = minute.isMultiple(of: 2)
            let round = [LessonAnswer(wordId: w("r0"), correct: !miss)]
            XCTAssertEqual(settle(&profile, "one", round, on: day(10).addingTimeInterval(Double(minute) * 60)).xpEarned, 0)
        }
    }

    // MARK: Once only

    func testTheSameAttemptIsRewardedOnce() throws {
        let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        let attempt = UUID()
        func record(_ id: UUID) throws -> LessonOutcome {
            try store.recordSession(attemptId: id, lessonId: l("one"), answers: answers(3), economy: economy, features: everything, totalLessons: 3, now: day(10), calendar: calendar)
        }
        let first = try record(attempt)
        let saved = store.profile
        for _ in 0..<5 { XCTAssertEqual(try record(attempt), first, "a repeat shows the same result") }
        XCTAssertEqual(store.profile, saved, "and changes nothing")
        XCTAssertTrue(try record(UUID()).replayed, "a new play-through is a replay")
    }

    func testAFailedSaveCanBeRetriedWithTheSameAttempt() throws {
        let store = FlakyProgress(base: try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil))
        let content = try LegacyContentSource().load(bundle: .main)
        let session = LearningSession(content: content, store: store, entitlements: ConfigEntitlementService(),
                                      assets: BundleAssetLocator(content: content), cues: CueRecorder())
        let lesson = content.allLessons[0]
        let played = lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) }
        let attempt = UUID()
        store.failing = true
        XCTAssertNil(session.record(attemptId: attempt, lessonId: lesson.id, answers: played))
        XCTAssertNotNil(session.lastError)
        XCTAssertEqual(session.profile.xp, 0)
        store.failing = false
        XCTAssertEqual(session.record(attemptId: attempt, lessonId: lesson.id, answers: played)?.replayed, false)
        let xp = session.profile.xp
        XCTAssertGreaterThan(xp, 0)
        _ = session.record(attemptId: attempt, lessonId: lesson.id, answers: played)
        XCTAssertEqual(session.profile.xp, xp)
    }

    func testBadgesAreGivenOnce() {
        var profile = LearnerProfile.empty
        XCTAssertEqual(settle(&profile, "one", answers(3)).newAchievements, ["first-word", "first-lesson", "perfect-lesson", "vocabulary-explorer"])
        XCTAssertEqual(settle(&profile, "one", answers(3)).newAchievements, [])
        XCTAssertEqual(settle(&profile, "two", answers(3)).newAchievements, ["five-lessons"], "the milestone comes from the configuration")
        XCTAssertEqual(settle(&profile, "three", answers(3)).newAchievements, ["kashmiri-champion"])
        XCTAssertEqual(Set(profile.achievementIds).count, profile.achievementIds.count)
    }

    func testBadgeProgressAndServerKeys() {
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(2, wrong: 1), features: FeatureFlags())
        let badges = AchievementCatalog.all(economy: economy, totalLessons: 3)
        XCTAssertEqual(badges.first { $0.id == "vocabulary-explorer" }?.progress(in: profile), 2)
        XCTAssertEqual(badges.first { $0.id == "five-lessons" }?.title, "2 Lessons", "the title never contradicts the milestone")
        for badge in badges { XCTAssertNotNil(badge.id.wholeMatch(of: /[a-zA-Z0-9._-]{1,64}/), badge.id) }
        XCTAssertFalse(AchievementCatalog.all(economy: economy, totalLessons: 0).contains { $0.id == "kashmiri-champion" })
    }

    // MARK: Days

    func testDailyGoalIsMetOnceAndStartsFreshEachDay() {
        var profile = LearnerProfile.empty
        profile.dailyGoal = 40
        XCTAssertEqual(settle(&profile, "one", answers(3, wrong: 1)).dailyGoal, .init(goal: 40, before: 0, after: 30))
        let crossing = settle(&profile, "two", answers(2, wrong: 1)).dailyGoal
        XCTAssertEqual(crossing?.justMet, true)
        XCTAssertEqual(settle(&profile, "three", answers(2, wrong: 1)).dailyGoal?.justMet, false, "already met today")
        XCTAssertEqual(RewardEngine.dailyXP(of: profile, now: day(10, hour: 23), calendar: calendar), 70)
        XCTAssertEqual(RewardEngine.dailyXP(of: profile, now: day(11, hour: 0), calendar: calendar), 0, "yesterday's XP is not shown as today's")
    }

    func testNoGoalMeansNoGoalCard() {
        var profile = LearnerProfile.empty
        XCTAssertNil(settle(&profile, "one", answers(3)).dailyGoal)
    }

    func testStreakAllowsOneRestDay() {
        var profile = LearnerProfile.empty
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(10)).streak, 1)
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(10, hour: 20)).streak, 1)
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(11)).streak, 2)
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(13)).streak, 3, "the 12th was a rest day")
        XCTAssertEqual(RewardEngine.streak(of: profile, now: day(15), calendar: calendar), 3)
        XCTAssertEqual(RewardEngine.streak(of: profile, now: day(16), calendar: calendar), 0, "simply not shown any more")
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(16)).streak, 1)
    }

    func testAClockSetBackDoesNotBreakTheStreak() {
        var profile = LearnerProfile.empty
        settle(&profile, "one", answers(1), on: day(10))
        settle(&profile, "one", answers(1), on: day(11))
        XCTAssertEqual(settle(&profile, "one", answers(1), on: day(9)).streak, 2)
    }

    // MARK: Balance

    /// What the bundled lessons pay now that boards score each word (open question from M4).
    func testEveryBundledLessonPaysASensibleAmount() throws {
        let content = try LegacyContentSource().load(bundle: .main)
        var report: [String] = []
        for mode in LearnerMode.allCases {
            var profile = LearnerProfile.empty
            var done: [CurriculumLesson] = []
            for unit in content.courses.flatMap(\.units) {
                for lesson in unit.lessons {
                    let plan = ExerciseEngine().makePlan(ExerciseContext(
                        lesson: lesson, mode: mode, wordsById: content.wordsById, unitWords: content.words(in: unit), completedLessons: done,
                        wordStats: profile.wordStats, seed: 1, quickSeconds: 12, canPlay: { _ in true }))
                    let count = Self.scoredAnswers(plan)
                    let review = plan.activities.contains { if case .choice(let question) = $0 { return question.isReview } else { return false } }
                    let played = (0..<count).map { LessonAnswer(wordId: lesson.wordIds[$0 % lesson.wordIds.count], correct: true, isReview: review && $0 == 0) }
                    let outcome = RewardEngine.settle(profile: &profile, lessonId: lesson.id, answers: played, economy: content.economy)
                    report.append("\(mode.rawValue) \(lesson.legacyKey ?? ""): \(count) answers, \(outcome.xpEarned) XP")
                    XCTAssertTrue((50...250).contains(outcome.xpEarned), report.last!)
                    done.append(lesson)
                }
            }
            report.append("\(mode.rawValue) total: \(profile.xp) XP")
        }
        let note = XCTAttachment(string: report.joined(separator: "\n"))
        note.lifetime = .keepAlways
        add(note)
        print("BALANCE", report.joined(separator: " | "))
    }

    private static func scoredAnswers(_ plan: LessonPlan) -> Int {
        plan.activities.reduce(0) { sum, activity in
            switch activity {
            case .discover: return sum
            case .choice, .build: return sum + 1
            case .match(let board): return sum + board.tokens.count
            case .memory(let challenge): return sum + challenge.pairCount
            case .quick(let quick): return sum + quick.rounds.count
            }
        }
    }

    // MARK: Published configuration

    func testAPublishedPackageSetsFlagsAndPerLessonRewards() throws {
        var package = try JSONDecoder().decode(Contract.ContentPackage.self, from: Data(ContentContractTests.packageJSON.utf8))
        let configuration = try AppContentConfiguration.bundled()
        XCTAssertEqual(try ContentPackageMapper().map(package, configuration: configuration).features, configuration.features, "packages without flags keep the bundled ones")

        let base = package.rewardConfigurations[0]
        var main = base, special = base
        main.id = UUID(); main.key = "default"; main.lessonMilestone = 4; main.explorerWordCount = 9; main.quickChallengeSeconds = 20
        special.id = UUID(); special.key = "festival"; special.xpPerCorrect = 25
        package.rewardConfigurations = [special, main]
        package.features = ["badges": true, "learnerModePicker": true, "somethingNew": true]
        package.lessons[0].rewardConfigurationId = special.id
        let content = try ContentPackageMapper().map(package, configuration: configuration)
        XCTAssertEqual(content.features, FeatureFlags(badges: true), "unknown flags are ignored and missing ones are off")
        XCTAssertEqual(content.economy.xpPerCorrect, 12, "the default is found by key, not by position")
        XCTAssertEqual([content.economy.lessonMilestone, content.economy.explorerWordCount, content.economy.quickChallengeSeconds], [4, 9, 20])
        XCTAssertEqual(content.economy(for: package.lessons[0].id).xpPerCorrect, 25)

        package.lessons[0].rewardConfigurationId = UUID()
        let fallback = try ContentPackageMapper().map(package, configuration: configuration)
        XCTAssertEqual(fallback.economy(for: package.lessons[0].id), fallback.economy)
        XCTAssertTrue(fallback.issues.contains { $0.code == "unknown_reward_configuration" })
    }

    // MARK: Celebration

    private func finish(_ indexes: ClosedRange<Int>, features: FeatureFlags) throws -> LessonFinish {
        var content = try LegacyContentSource().load(bundle: .main)
        content.features = features
        let session = LearningSession(content: content, store: try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil),
                                      entitlements: ConfigEntitlementService(), assets: BundleAssetLocator(content: content), cues: CueRecorder())
        func path() -> [PathUnit] { LessonPlanner().units(content: content, profile: session.profile, entitlements: session.entitlements) }
        var result: LessonFinish?
        for index in indexes {
            let before = path(), lesson = before.flatMap(\.lessons)[index]
            let outcome = try XCTUnwrap(session.record(lessonId: lesson.id, answers: lesson.lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) }))
            result = LessonFinish(lesson: lesson, outcome: outcome, before: before, after: path(), content: content)
        }
        return try XCTUnwrap(result)
    }

    func testCelebrationShowsOnlyWhatHappened() throws {
        let plain = CelebrationScript(try finish(0...0, features: FeatureFlags()))
        XCTAssertEqual(plain.pages, [.summary])
        XCTAssertEqual(plain.steps.map(\.beat), [.title, .star(1), .star(2), .star(3), .xp, .details])

        let badges = try finish(0...0, features: everything)
        XCTAssertEqual(CelebrationScript(badges).pages, [.summary, .badges])
        XCTAssertEqual(badges.badges.map(\.id), badges.outcome.newAchievements)
        XCTAssertNotNil(badges.next)
    }

    func testFinishingALocationShowsTheNextOne() throws {
        let result = try finish(0...1, features: FeatureFlags())
        XCTAssertEqual(CelebrationScript(result).pages, [.summary, .place])
        XCTAssertEqual(result.openedPlace?.kind, .village)
        XCTAssertFalse(result.pathFinished)
    }

    func testFinishingEverythingEndsThePath() throws {
        let result = try finish(0...11, features: everything)
        XCTAssertTrue(result.pathFinished)
        XCTAssertNil(result.next)
        XCTAssertNil(result.openedPlace)
        XCTAssertTrue(result.badges.contains { $0.id == "kashmiri-champion" })
    }

    func testCelebrationIsShortEnoughForAChild() throws {
        XCTAssertLessThan(CelebrationScript(try finish(0...0, features: everything)).duration, 6)
    }

    func testSparklesTravelFromTheStarsToTheCounter() {
        let from = CGPoint(x: 10, y: 20), to = CGPoint(x: 200, y: 300)
        XCTAssertEqual(ArcFlight.point(0, from: from, to: to, bend: 80), from)
        XCTAssertEqual(ArcFlight.point(1, from: from, to: to, bend: 80), to)
    }

    // MARK: Sound and touch

    func testEveryCueWithASoundRendersAPlayableRecording() throws {
        let soundless: Set<Cue> = [.tryAgain, .xp]
        for cue in [Cue.matched, .correct, .tryAgain, .lessonDone, .star(1), .star(2), .star(3), .xp, .goalMet, .badge, .placeOpened] {
            guard let score = PluckedNotes.scores[cue] else { XCTAssertTrue(soundless.contains(cue), "\(cue)"); continue }
            let player = try AVAudioPlayer(data: PluckedNotes.wav(score))
            XCTAssertTrue((0.3...2).contains(player.duration), "\(cue)")
        }
        XCTAssertNil(PluckedNotes.scores[.tryAgain], "a wrong answer never has a sound")
    }

    func testSoundAndTouchAreOnUntilSwitchedOff() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "cues-\(UUID().uuidString)"))
        XCTAssertTrue(CueSettings.isOn(CueSettings.soundsKey, defaults))
        defaults.set(false, forKey: CueSettings.soundsKey)
        XCTAssertFalse(CueSettings.isOn(CueSettings.soundsKey, defaults))
        XCTAssertTrue(CueSettings.isOn(CueSettings.hapticsKey, defaults))
    }

    func testRecordingStatesArePlayingIdleAndUnavailable() async throws {
        let player = WordAudioPlayer()
        player.play(url: nil)
        XCTAssertEqual(player.state, .unavailable)
        player.play(url: URL(fileURLWithPath: "/nowhere.mp3"))
        for _ in 0..<40 where player.state != .unavailable { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertEqual(player.state, .unavailable)

        let content = try LegacyContentSource().load(bundle: .main)
        let url = try XCTUnwrap(content.words.first?.audioAssetId.flatMap(BundleAssetLocator(content: content).localURL(for:)))
        player.play(url: url)
        for _ in 0..<80 where !player.isPlaying { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertTrue(player.isPlaying)
        player.stop()
        XCTAssertEqual(player.state, .idle)
    }
}
