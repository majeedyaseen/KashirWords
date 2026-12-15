import XCTest
@testable import KashirWords

final class KashirWordsTests: XCTestCase {

    func testBundledContentDecodesTheFullCourse() throws {
        let bundle = try lessonBundle()
        let content = try ContentRepository().load(bundle: bundle)

        XCTAssertEqual(content.words.count, 61)
        XCTAssertEqual(content.courses.count, 1)
        let units = content.courses[0].units
        XCTAssertEqual(units.map(\.id), ["vegetables", "relations", "numbers", "fruits", "colors", "animals"])
        XCTAssertEqual(units.flatMap(\.lessons).count, 12)
        XCTAssertTrue(units.allSatisfy { $0.entitlement == "free" })

        let lessonWordIds = units.flatMap(\.lessons).flatMap(\.wordIds)
        XCTAssertEqual(Set(lessonWordIds), Set(content.words.map(\.id)))
        XCTAssertEqual(lessonWordIds.count, content.words.count)

        XCTAssertTrue(content.features.learnerModePicker)
        XCTAssertFalse(content.features.streaks)
        XCTAssertFalse(content.features.badges)
        XCTAssertFalse(content.features.dailyGoal)
        XCTAssertFalse(content.features.parentalGate)
        XCTAssertFalse(content.features.subscriptions)
        XCTAssertFalse(content.features.hearts)
        XCTAssertEqual(content.economy.xpPerCorrect, 10)
        XCTAssertEqual(content.economy.stars(forAccuracy: 1), 3)
        XCTAssertEqual(content.economy.stars(forAccuracy: 0.8), 2)
        XCTAssertEqual(content.economy.stars(forAccuracy: 0.5), 1)
        XCTAssertEqual(
            content.entitlements.products.map(\.id),
            ["com.KashmiriWords.plus.monthly", "com.KashmiriWords.plus.yearly"]
        )
        XCTAssertTrue(content.entitlements.products.allSatisfy { $0.entitlement == "plus" })

        for word in content.words {
            XCTAssertNotNil(
                WordAudioPlayer.url(for: word.audio, in: bundle),
                "Missing audio for \(word.id) at \(word.audio)"
            )
        }
    }

    func testMissingFeatureFlagsUseSafeDefaults() throws {
        let flags = try JSONDecoder().decode(FeatureFlags.self, from: Data("{}".utf8))
        XCTAssertTrue(flags.learnerModePicker)
        XCTAssertFalse(flags.streaks)
        XCTAssertFalse(flags.badges)
        XCTAssertFalse(flags.dailyGoal)
        XCTAssertFalse(flags.parentalGate)
        XCTAssertFalse(flags.subscriptions)
        XCTAssertFalse(flags.hearts)

        let heartsOn = try JSONDecoder().decode(FeatureFlags.self, from: Data(#"{"hearts": true}"#.utf8))
        XCTAssertTrue(heartsOn.learnerModePicker)
        XCTAssertTrue(heartsOn.hearts)
    }

    func testRepositoryRejectsUnknownLessonWords() throws {
        let directory = try temporaryDirectory()
        try writeFixture(directory: directory, lessonWordIds: ["missing.word"])
        XCTAssertThrowsError(try ContentRepository().load(directory: directory)) { error in
            XCTAssertEqual(error as? ContentError, .unknownWord("missing.word"))
        }
    }

    func testPictureExercisesStayVisualAndStable() {
        let lesson = CurriculumLesson(
            id: "sample",
            title: "Sample",
            wordIds: ["a", "b"],
            exerciseCount: 4
        )
        let words = sampleWords()
        let pool = Array(words.values)
        let generator = ExerciseGenerator()
        let first = generator.makeSession(
            lesson: lesson,
            wordsById: words,
            distractorPool: pool,
            mode: .picture,
            seed: 42
        )
        let second = generator.makeSession(
            lesson: lesson,
            wordsById: words,
            distractorPool: pool,
            mode: .picture,
            seed: 42
        )

        XCTAssertEqual(first, second)
        XCTAssertEqual(first.count, 4)
        for exercise in first {
            XCTAssertEqual(exercise.kind, .listenChooseVisual)
            XCTAssertEqual(exercise.choices.count, 3)
            XCTAssertEqual(Set(exercise.choices.map(\.id)).count, exercise.choices.count)
            XCTAssertTrue(exercise.choices.contains { $0.id == exercise.correctWordId })
            XCTAssertTrue(exercise.choices.allSatisfy { pool.map(\.id).contains($0.id) || $0.id == exercise.prompt.id })
        }
        let promptIds: Set<String> = ["a", "b"]
        let choiceIds = Set(first.flatMap { $0.choices.map(\.id) })
        XCTAssertTrue(choiceIds.contains { !promptIds.contains($0) })
    }

    func testReaderExercisesUseBothQuestionKinds() {
        let lesson = CurriculumLesson(
            id: "sample",
            title: "Sample",
            wordIds: ["a", "b", "c"],
            exerciseCount: 4
        )
        let words = sampleWords()
        let exercises = ExerciseGenerator().makeSession(
            lesson: lesson,
            wordsById: words,
            distractorPool: Array(words.values),
            mode: .reader,
            seed: 7
        )

        XCTAssertEqual(exercises.map(\.kind), [
            .listenChooseRoman,
            .romanChooseEnglish,
            .listenChooseRoman,
            .romanChooseEnglish
        ])
        for exercise in exercises {
            XCTAssertEqual(exercise.choices.count, 4)
            XCTAssertEqual(Set(exercise.choices.map(\.id)).count, 4)
            XCTAssertTrue(exercise.choices.contains { $0.id == exercise.correctWordId })
        }
    }

    func testEntitlementsKeepFreeUnitsOpenAndPlusUnitsClosed() {
        let free = ConfigEntitlementService()
        XCTAssertTrue(free.canAccess(entitlement: "free"))
        XCTAssertFalse(free.canAccess(entitlement: "plus"))

        let plus = ConfigEntitlementService(unlocked: ["plus"])
        XCTAssertTrue(plus.canAccess(entitlement: "plus"))

        let content = sampleCourse()
        let planner = LessonPlanner()
        let locked = planner.units(content: content, profile: .empty, entitlements: free)
        XCTAssertEqual(locked[0].lessons[0].availability, .available)
        XCTAssertEqual(locked[0].lessons[1].availability, .upcoming)
        XCTAssertEqual(locked[1].lessons[0].availability, .lockedEntitlement)

        let unlocked = planner.units(content: content, profile: .empty, entitlements: plus)
        XCTAssertEqual(unlocked[1].lessons[0].availability, .upcoming)

        var profile = LearnerProfile.empty
        profile.lessonStats["one"] = LessonStat(stars: 3, bestAccuracy: 1, xpAwarded: 10, completedAt: Date(timeIntervalSince1970: 10))
        let afterFirst = planner.units(content: content, profile: profile, entitlements: free)
        XCTAssertEqual(afterFirst[0].lessons[0].availability, .completed)
        XCTAssertEqual(afterFirst[0].lessons[0].stars, 3)
        XCTAssertEqual(afterFirst[0].lessons[1].availability, .available)
        XCTAssertEqual(afterFirst[1].lessons[0].availability, .lockedEntitlement)
    }

    func testProgressRecordsStarsXpAndDueDates() throws {
        let directory = try temporaryDirectory()
        let store = try ProgressStore(directory: directory)
        try store.setMode(.picture)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let economy = EconomyConfig(
            xpPerCorrect: 10,
            starThresholds: [
                StarThreshold(minimumAccuracy: 0, stars: 1),
                StarThreshold(minimumAccuracy: 0.6, stars: 2),
                StarThreshold(minimumAccuracy: 0.85, stars: 3)
            ],
            dailyGoalOptions: [20]
        )
        let answers = [
            LessonAnswer(wordId: "a", correct: true),
            LessonAnswer(wordId: "b", correct: true),
            LessonAnswer(wordId: "a", correct: false)
        ]
        let outcome = try store.recordSession(lessonId: "lesson-1", answers: answers, economy: economy, now: now)

        XCTAssertEqual(outcome.stars, 2)
        XCTAssertEqual(outcome.xpEarned, 20)
        XCTAssertEqual(store.profile.xp, 20)
        XCTAssertEqual(store.profile.mode, .picture)
        XCTAssertEqual(store.profile.wordStats["a"]?.correct, 1)
        XCTAssertEqual(store.profile.wordStats["a"]?.incorrect, 1)
        XCTAssertEqual(store.profile.wordStats["a"]?.dueDate, now)
        XCTAssertEqual(store.profile.wordStats["b"]?.dueDate, now.addingTimeInterval(86_400))
        XCTAssertEqual(store.profile.lessonStats["lesson-1"]?.stars, 2)
        XCTAssertNotNil(store.profile.lessonStats["lesson-1"]?.completedAt)

        let reloaded = try ProgressStore(directory: directory)
        XCTAssertEqual(reloaded.profile, store.profile)

        let perfect = try reloaded.recordSession(
            lessonId: "lesson-1",
            answers: [LessonAnswer(wordId: "a", correct: true)],
            economy: economy,
            now: now
        )
        XCTAssertEqual(perfect.stars, 3)
        XCTAssertEqual(reloaded.profile.xp, 30)
        XCTAssertEqual(reloaded.profile.lessonStats["lesson-1"]?.stars, 3)
    }

    func testCorruptProgressStartsFresh() throws {
        let directory = try temporaryDirectory()
        let file = directory.appendingPathComponent("learner-profile.json")
        try Data("not json".utf8).write(to: file)
        let store = try ProgressStore(directory: directory)
        XCTAssertEqual(store.profile, .empty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.appendingPathExtension("bad").path))
    }

    private func lessonBundle() throws -> Bundle {
        let candidates = [Bundle.main, Bundle(identifier: "com.KashmiriWords")].compactMap { $0 }
        for bundle in candidates {
            if bundle.url(forResource: "lexicon", withExtension: "json", subdirectory: "Content") != nil
                || bundle.url(forResource: "lexicon", withExtension: "json") != nil {
                return bundle
            }
        }
        XCTFail("Bundled lesson JSON was not found")
        return Bundle.main
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func writeFixture(directory: URL, lessonWordIds: [String]) throws {
        let lexicon = """
        {"words":[{"id":"a","category":"sample","english":"A","kashmiriRoman":"Aa","audio":"a.mp3","visual":{"kind":"emoji","value":"A"}}]}
        """
        let curriculum = """
        {"courses":[{"id":"course","title":"Course","units":[{"id":"unit","title":"Unit","entitlement":"free","symbolName":"leaf","lessons":[{"id":"lesson","title":"Lesson","wordIds":\(lessonWordIds.jsonArray),"exerciseCount":1}]}]}]}
        """
        try lexicon.write(to: directory.appendingPathComponent("lexicon.json"), atomically: true, encoding: .utf8)
        try curriculum.write(to: directory.appendingPathComponent("curriculum.json"), atomically: true, encoding: .utf8)
        try "{}".write(to: directory.appendingPathComponent("features.json"), atomically: true, encoding: .utf8)
        try #"{"xpPerCorrect":10,"starThresholds":[],"dailyGoalOptions":[]}"#.write(
            to: directory.appendingPathComponent("economy.json"),
            atomically: true,
            encoding: .utf8
        )
        try #"{"products":[]}"#.write(to: directory.appendingPathComponent("entitlements.json"), atomically: true, encoding: .utf8)
    }

    private func sampleWords() -> [String: LexiconWord] {
        Dictionary(uniqueKeysWithValues: ["a", "b", "c", "d"].map { id in
            (id, LexiconWord(
                id: id,
                category: "sample",
                english: id.uppercased(),
                kashmiriRoman: id,
                kashmiriScript: nil,
                audio: "\(id).mp3",
                visual: WordVisual(kind: .emoji, value: id)
            ))
        })
    }

    private func sampleCourse() -> LearningContent {
        let first = CurriculumUnit(
            id: "free-unit",
            title: "Free",
            entitlement: "free",
            symbolName: "leaf",
            lessons: [
                CurriculumLesson(id: "one", title: "One", wordIds: ["a"], exerciseCount: 1),
                CurriculumLesson(id: "two", title: "Two", wordIds: ["b"], exerciseCount: 1)
            ]
        )
        let plus = CurriculumUnit(
            id: "plus-unit",
            title: "Plus",
            entitlement: "plus",
            symbolName: "lock",
            lessons: [
                CurriculumLesson(id: "three", title: "Three", wordIds: ["c"], exerciseCount: 1)
            ]
        )
        return LearningContent(
            words: [],
            wordsById: [:],
            courses: [CurriculumCourse(id: "course", title: "Course", units: [first, plus])],
            features: FeatureFlags(),
            economy: EconomyConfig(xpPerCorrect: 10, starThresholds: [], dailyGoalOptions: []),
            entitlements: EntitlementsConfig(products: [])
        )
    }
}

private extension Array where Element == String {
    var jsonArray: String {
        let quoted = map { "\"\($0)\"" }.joined(separator: ",")
        return "[\(quoted)]"
    }
}
