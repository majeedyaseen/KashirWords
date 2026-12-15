import XCTest
@testable import KashirWords

@MainActor
final class KashirWordsTests: XCTestCase {

    func testBundledContentDecodesTheFullCourse() throws {
        let bundle = try lessonBundle()
        let content = try LegacyContentSource().load(bundle: bundle)

        XCTAssertEqual(content.words.count, 61)
        XCTAssertEqual(content.courses.count, 1)
        let units = content.courses[0].units
        XCTAssertEqual(units.map(\.legacyKey), ["vegetables", "relations", "numbers", "fruits", "colors", "animals"])
        XCTAssertEqual(units.flatMap(\.lessons).count, 12)
        XCTAssertTrue(units.flatMap(\.lessons).allSatisfy { $0.entitlement == "free" })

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

        let locator = BundleAssetLocator(bundle: bundle, content: content)
        for word in content.words {
            XCTAssertNotNil(
                word.audioAssetId.flatMap(locator.localURL(for:)),
                "Missing audio for \(word.legacyKey ?? word.id.uuidString)"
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
        XCTAssertThrowsError(try LegacyContentSource().load(directory: directory)) { error in
            XCTAssertEqual(error as? ContentError, .unknownWord("missing.word"))
        }
    }

    func testPictureExercisesStayVisualAndStable() {
        let lesson = CurriculumLesson(
            id: l("sample"),
            title: "Sample",
            wordIds: [w("a"), w("b")],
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
        let promptIds: Set<UUID> = [w("a"), w("b")]
        let choiceIds = Set(first.flatMap { $0.choices.map(\.id) })
        XCTAssertTrue(choiceIds.contains { !promptIds.contains($0) })
    }

    func testReaderExercisesUseBothQuestionKinds() {
        let lesson = CurriculumLesson(
            id: l("sample"),
            title: "Sample",
            wordIds: [w("a"), w("b"), w("c")],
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
        profile.lessonStats[l("one")] = LessonStat(stars: 3, bestAccuracy: 1, xpAwarded: 10, completedAt: Date(timeIntervalSince1970: 10))
        let afterFirst = planner.units(content: content, profile: profile, entitlements: free)
        XCTAssertEqual(afterFirst[0].lessons[0].availability, .completed)
        XCTAssertEqual(afterFirst[0].lessons[0].stars, 3)
        XCTAssertEqual(afterFirst[0].lessons[1].availability, .available)
        XCTAssertEqual(afterFirst[1].lessons[0].availability, .lockedEntitlement)
    }

    func testProgressRecordsStarsXpAndDueDates() throws {
        let storeURL = try temporaryDirectory().appendingPathComponent("Progress.store")
        let store = try SwiftDataProgressRepository(storeURL: storeURL, legacyProfile: nil)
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
            LessonAnswer(wordId: w("a"), correct: true),
            LessonAnswer(wordId: w("b"), correct: true),
            LessonAnswer(wordId: w("a"), correct: false)
        ]
        let outcome = try store.recordSession(lessonId: l("lesson-1"), answers: answers, economy: economy, now: now)

        XCTAssertEqual(outcome.stars, 2)
        XCTAssertEqual(outcome.xpEarned, 20)
        XCTAssertEqual(store.profile.xp, 20)
        XCTAssertEqual(store.profile.mode, .picture)
        XCTAssertEqual(store.profile.wordStats[w("a")]?.correct, 1)
        XCTAssertEqual(store.profile.wordStats[w("a")]?.incorrect, 1)
        XCTAssertEqual(store.profile.wordStats[w("a")]?.dueDate, now)
        XCTAssertEqual(store.profile.wordStats[w("b")]?.dueDate, now.addingTimeInterval(86_400))
        XCTAssertEqual(store.profile.lessonStats[l("lesson-1")]?.stars, 2)
        XCTAssertNotNil(store.profile.lessonStats[l("lesson-1")]?.completedAt)

        let reloaded = try SwiftDataProgressRepository(storeURL: storeURL, legacyProfile: nil)
        XCTAssertEqual(reloaded.profile, store.profile)

        let perfect = try reloaded.recordSession(
            lessonId: l("lesson-1"),
            answers: [LessonAnswer(wordId: w("a"), correct: true)],
            economy: economy,
            now: now
        )
        XCTAssertEqual(perfect.stars, 3)
        XCTAssertEqual(reloaded.profile.xp, 30)
        XCTAssertEqual(reloaded.profile.lessonStats[l("lesson-1")]?.stars, 3)
    }

    func testCorruptLegacyProgressStartsFreshAndLeavesTheFileAlone() throws {
        let directory = try temporaryDirectory()
        let file = directory.appendingPathComponent("learner-profile.json")
        try Data("not json".utf8).write(to: file)
        let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: LegacyProfileFile(directory: directory))
        XCTAssertEqual(store.profile, .empty)
        guard case .skippedUnreadable = store.legacyImport else {
            return XCTFail("Expected the unreadable legacy file to be reported, got \(store.legacyImport)")
        }
        XCTAssertEqual(try Data(contentsOf: file), Data("not json".utf8))
    }

    func testEconomyBonusesDecodeAndReplaysDoNotFarmXP() throws {
        let content = try LegacyContentSource().load(bundle: try lessonBundle())
        XCTAssertEqual(content.economy.perfectLessonBonus, 15)
        XCTAssertEqual(content.economy.reviewBonus, 5)
        XCTAssertEqual(content.economy.replayXpScale, 0)
        XCTAssertEqual(content.economy.quickChallengeSeconds, 12)
        XCTAssertEqual(content.economy.explorerWordCount, 15)
        XCTAssertEqual(content.economy.lessonMilestone, 5)
        XCTAssertEqual(content.economy.stars(forAccuracy: 0.85), 3)
        XCTAssertEqual(content.economy.stars(forAccuracy: 0.6), 2)

        let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        let economy = content.economy
        let first = try store.recordSession(
            lessonId: l("lesson-1"),
            answers: [
                LessonAnswer(wordId: w("a"), correct: true),
                LessonAnswer(wordId: w("b"), correct: true, isReview: true)
            ],
            economy: economy,
            now: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(first.stars, 3)
        XCTAssertEqual(first.xpEarned, 20 + 15 + 5)
        XCTAssertFalse(first.replayed)

        let replay = try store.recordSession(
            lessonId: l("lesson-1"),
            answers: [LessonAnswer(wordId: w("a"), correct: true)],
            economy: economy,
            now: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(replay.xpEarned, 0)
        XCTAssertTrue(replay.replayed)
        XCTAssertEqual(store.profile.xp, first.xpEarned)
    }

    func testV2ProgressFileIsImportedOnceIntoSwiftData() throws {
        let directory = try temporaryDirectory()
        let file = directory.appendingPathComponent("learner-profile.json")
        let legacy = """
        {
          "lessonStats": {
            "lesson-1": {
              "bestAccuracy": 1,
              "completedAt": "2023-11-14T22:13:20Z",
              "stars": 3,
              "xpAwarded": 10
            }
          },
          "mode": "picture",
          "wordStats": {
            "a": { "correct": 1, "incorrect": 0 }
          },
          "xp": 10
        }
        """
        try legacy.write(to: file, atomically: true, encoding: .utf8)
        let original = try Data(contentsOf: file)
        let storeURL = directory.appendingPathComponent("Progress.store")
        let store = try SwiftDataProgressRepository(storeURL: storeURL, legacyProfile: LegacyProfileFile(directory: directory))
        XCTAssertEqual(store.legacyImport, .imported)
        XCTAssertEqual(try Data(contentsOf: file), original, "The V2 file is kept untouched after import")
        XCTAssertEqual(store.profile.mode, .picture)
        XCTAssertEqual(store.profile.xp, 10)
        XCTAssertEqual(store.profile.lessonStats[l("lesson-1")]?.stars, 3)
        XCTAssertEqual(store.profile.lessonStats[l("lesson-1")]?.attempts, 0)
        XCTAssertEqual(store.profile.wordStats[w("a")]?.correct, 1)
        XCTAssertEqual(store.profile.nickname, "")
        XCTAssertEqual(store.profile.achievementIds, [])
        XCTAssertEqual(store.profile.streakCount, 0)
        XCTAssertEqual(store.profile.memoryPerfects, 0)

        // Imported once: reopening reads SwiftData and ignores later changes to the old file.
        try #"{"xp": 999}"#.write(to: file, atomically: true, encoding: .utf8)
        let reopened = try SwiftDataProgressRepository(storeURL: storeURL, legacyProfile: LegacyProfileFile(directory: directory))
        XCTAssertEqual(reopened.legacyImport, .notNeeded)
        XCTAssertEqual(reopened.profile, store.profile)
    }

    func testLegacySlugKeyedProgressConvertsToSeedIDsAndUUIDKeysWin() throws {
        let json = """
        {"wordStats":{"vegetables.brinjal":{"correct":2,"incorrect":0},
                      "\(w("vegetables.carrot").uuidString)":{"correct":5,"incorrect":1},
                      "vegetables.carrot":{"correct":1,"incorrect":9}},
         "lessonStats":{"vegetables-1":{"stars":3,"bestAccuracy":1,"xpAwarded":40}}, "xp":40}
        """
        let profile = try JSONDecoder().decode(LearnerProfile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.wordStats[w("vegetables.brinjal")]?.correct, 2)
        XCTAssertEqual(profile.wordStats[w("vegetables.carrot")]?.correct, 5, "UUID-keyed entry wins over its legacy slug")
        XCTAssertEqual(profile.wordStats.count, 2)
        XCTAssertEqual(profile.lessonStats[l("vegetables-1")]?.stars, 3)

        let reencoded = try JSONDecoder().decode(LearnerProfile.self, from: try JSONEncoder().encode(profile))
        XCTAssertEqual(reencoded, profile)
    }

    func testAchievementsStreaksAndDailyGoalsFollowFeatureFlags() throws {
        let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let economy = EconomyConfig(
            xpPerCorrect: 10,
            starThresholds: [
                StarThreshold(minimumAccuracy: 0, stars: 1),
                StarThreshold(minimumAccuracy: 0.6, stars: 2),
                StarThreshold(minimumAccuracy: 0.85, stars: 3)
            ],
            dailyGoalOptions: [20],
            perfectLessonBonus: 15,
            reviewBonus: 5,
            replayXpScale: 0,
            explorerWordCount: 15,
            lessonMilestone: 5
        )
        var flags = FeatureFlags()
        flags.badges = true
        flags.streaks = true
        flags.dailyGoal = true
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let outcome = try store.recordSession(
            lessonId: l("one"),
            answers: [LessonAnswer(wordId: w("a"), correct: true)],
            economy: economy,
            features: flags,
            memoryPerfect: true,
            totalLessons: 2,
            now: day,
            calendar: calendar
        )
        XCTAssertEqual(outcome.stars, 3)
        XCTAssertTrue(outcome.newAchievements.contains("first-word"))
        XCTAssertTrue(outcome.newAchievements.contains("first-lesson"))
        XCTAssertTrue(outcome.newAchievements.contains("perfect-lesson"))
        XCTAssertTrue(outcome.newAchievements.contains("memory-master"))
        XCTAssertFalse(outcome.newAchievements.contains("kashmiri-champion"))
        XCTAssertEqual(store.profile.streakCount, 1)
        XCTAssertEqual(store.profile.dailyXP, outcome.xpEarned)

        let nextDay = calendar.date(byAdding: .day, value: 1, to: day)!
        _ = try store.recordSession(
            lessonId: l("two"),
            answers: [LessonAnswer(wordId: w("b"), correct: true)],
            economy: economy,
            features: flags,
            totalLessons: 2,
            now: nextDay,
            calendar: calendar
        )
        XCTAssertEqual(store.profile.streakCount, 2)
        XCTAssertTrue(store.profile.achievementIds.contains("kashmiri-champion"))

        let later = calendar.date(byAdding: .day, value: 3, to: nextDay)!
        _ = try store.recordSession(
            lessonId: l("two"),
            answers: [LessonAnswer(wordId: w("b"), correct: false)],
            economy: economy,
            features: flags,
            totalLessons: 2,
            now: later,
            calendar: calendar
        )
        XCTAssertEqual(store.profile.streakCount, 1)
        XCTAssertEqual(store.profile.dailyXPDay, DayStamp.key(later, calendar: calendar))

        let quiet = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        _ = try quiet.recordSession(
            lessonId: l("one"),
            answers: [LessonAnswer(wordId: w("a"), correct: true)],
            economy: economy,
            features: FeatureFlags(),
            memoryPerfect: true,
            now: day
        )
        XCTAssertTrue(quiet.profile.achievementIds.isEmpty)
        XCTAssertEqual(quiet.profile.streakCount, 0)
        XCTAssertEqual(quiet.profile.dailyXP, 0)
        XCTAssertEqual(quiet.profile.memoryPerfects, 1)
    }

    func testRomanTilesOnlyUseReliableSingleWords() {
        XCTAssertEqual(RomanTiles.solution(for: "Boi"), ["B", "o", "i"])
        XCTAssertEqual(RomanTiles.solution(for: "Vaangan"), ["Va", "an", "gan"])
        XCTAssertNil(RomanTiles.solution(for: "Zi"))
        XCTAssertNil(RomanTiles.solution(for: "Shimla Marchivangun"))
        XCTAssertFalse(AnswerCheck.choice(selectedId: UUID(), exercise: sampleExercise()))
        XCTAssertTrue(AnswerCheck.build(placed: ["B", "o", "i"], solution: ["B", "o", "i"]))
        XCTAssertFalse(AnswerCheck.build(placed: ["o", "B", "i"], solution: ["B", "o", "i"]))
    }

    func testPictureModeMixesListeningPicturesAndMemory() {
        let lesson = CurriculumLesson(
            id: l("garden"),
            title: "Garden",
            wordIds: [w("a"), w("b"), w("c"), w("d"), w("e")],
            exerciseCount: 6
        )
        let words = pictureWords()
        let activities = LessonComposer().makeActivities(
            lesson: lesson,
            wordsById: words,
            distractorPool: Array(words.values),
            mode: .picture,
            reviewWords: [],
            seed: 42,
            quickSeconds: 12
        )
        let again = LessonComposer().makeActivities(
            lesson: lesson,
            wordsById: words,
            distractorPool: Array(words.values),
            mode: .picture,
            reviewWords: [],
            seed: 42,
            quickSeconds: 12
        )
        XCTAssertEqual(activities, again)
        XCTAssertEqual(activities.count, 6)
        XCTAssertEqual(activities.filter { if case .memory = $0 { return true }; return false }.count, 1)
        let choices = activities.compactMap { activity -> Exercise? in
            if case .choice(let exercise, let review) = activity {
                XCTAssertFalse(review)
                return exercise
            }
            return nil
        }
        XCTAssertTrue(choices.contains { $0.kind == .listenChooseVisual })
        XCTAssertTrue(choices.contains { $0.kind == .visualChooseRoman })
        for exercise in choices {
            XCTAssertEqual(exercise.choices.count, 3)
            XCTAssertTrue(exercise.choices.contains { $0.id == exercise.correctWordId })
            XCTAssertTrue(AnswerCheck.choice(selectedId: exercise.correctWordId, exercise: exercise))
        }
    }

    func testReaderModeUsesWordsMemoryBuildAndQuickRounds() {
        let lesson = CurriculumLesson(
            id: l("family"),
            title: "Family",
            wordIds: [w("boi"), w("moul"), w("beni"), w("moaj")],
            exerciseCount: 6
        )
        let words = readerWords()
        let activities = LessonComposer().makeActivities(
            lesson: lesson,
            wordsById: words,
            distractorPool: Array(words.values),
            mode: .reader,
            reviewWords: [words[w("extra")]!],
            seed: 9,
            quickSeconds: 12
        )
        XCTAssertTrue(activities.contains { if case .build = $0 { return true }; return false })
        XCTAssertTrue(activities.contains { if case .quick(let quick) = $0 { return quick.rounds.count == 3 && quick.seconds == 12 }; return false })
        let kinds = activities.compactMap { activity -> ExerciseKind? in
            if case .choice(let exercise, _) = activity { return exercise.kind }
            return nil
        }
        XCTAssertTrue(kinds.contains(.listenChooseRoman))
        XCTAssertTrue(kinds.contains(.romanChooseEnglish))
        if case .choice(_, let review) = activities.last {
            XCTAssertTrue(review)
        } else {
            XCTFail("Expected a review choice")
        }
        if case .build(let challenge) = activities.first(where: { if case .build = $0 { return true }; return false }) {
            XCTAssertEqual(challenge.solution, RomanTiles.solution(for: challenge.word.kashmiriRoman))
            XCTAssertTrue(challenge.tiles.count >= challenge.solution.count)
        } else {
            XCTFail("Expected a word build")
        }
    }

    func testComposerStaysInsideTheRealLexiconForBothModes() throws {
        let bundle = try lessonBundle()
        let content = try LegacyContentSource().load(bundle: bundle)
        let known = Set(content.words.map(\.id))
        let locator = BundleAssetLocator(bundle: bundle, content: content)
        for unit in content.courses[0].units {
            for lesson in unit.lessons {
                for mode in LearnerMode.allCases {
                    let activities = LessonComposer().makeActivities(
                        lesson: lesson,
                        wordsById: content.wordsById,
                        distractorPool: content.words(in: unit),
                        mode: mode,
                        reviewWords: [],
                        seed: ExerciseGenerator.stableSeed(for: lesson.seedKey),
                        quickSeconds: content.economy.quickChallengeSeconds
                    )
                    XCTAssertFalse(activities.isEmpty, lesson.title)
                    for id in activities.flatMap(\.referencedWordIds) {
                        XCTAssertTrue(known.contains(id), "\(id)")
                        XCTAssertNotNil(content.wordsById[id]?.audioAssetId.flatMap(locator.localURL(for:)))
                    }
                }
            }
        }
    }

    func testParentGateAnswerMatchesTheSum() {
        let puzzle = ParentGate.puzzle(seed: 99)
        XCTAssertEqual(puzzle.answer, puzzle.left + puzzle.right)
        XCTAssertGreaterThanOrEqual(puzzle.left, 4)
        XCTAssertGreaterThanOrEqual(puzzle.right, 3)
        XCTAssertEqual(ParentGate.puzzle(seed: 99).left, puzzle.left)
    }

    private func sampleExercise() -> Exercise {
        let word = pictureWords()[w("a")]!
        return Exercise(id: "x", kind: .listenChooseVisual, prompt: word, choices: [word], correctWordId: word.id)
    }

    private func pictureWords() -> [UUID: LexiconWord] {
        Dictionary(uniqueKeysWithValues: ["a", "b", "c", "d", "e"].map { id in
            (w(id), testWord(id, english: id.uppercased(), roman: "Word\(id)", visual: WordVisual(kind: .emoji, value: id)))
        })
    }

    private func readerWords() -> [UUID: LexiconWord] {
        let romans = ["boi": "Boi", "moul": "Moul", "beni": "Beni", "moaj": "Moaj", "extra": "Akh"]
        return Dictionary(uniqueKeysWithValues: romans.map { id, roman in
            (w(id), testWord(id, english: id.capitalized, roman: roman, visual: WordVisual(kind: .emoji, value: "A")))
        })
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

    private func sampleWords() -> [UUID: LexiconWord] {
        Dictionary(uniqueKeysWithValues: ["a", "b", "c", "d"].map { id in
            (w(id), testWord(id, english: id.uppercased(), roman: id, visual: WordVisual(kind: .emoji, value: id)))
        })
    }

    private func sampleCourse() -> LearningContent {
        let first = CurriculumUnit(
            id: SeedIdentity.id(.category, "free-unit"),
            title: "Free",
            symbolName: "leaf",
            lessons: [
                CurriculumLesson(id: l("one"), title: "One", wordIds: [w("a")], exerciseCount: 1),
                CurriculumLesson(id: l("two"), title: "Two", wordIds: [w("b")], exerciseCount: 1)
            ]
        )
        let plus = CurriculumUnit(
            id: SeedIdentity.id(.category, "plus-unit"),
            title: "Plus",
            symbolName: "lock",
            lessons: [
                CurriculumLesson(id: l("three"), title: "Three", wordIds: [w("c")], exerciseCount: 1, entitlement: "plus")
            ]
        )
        return LearningContent(
            words: [],
            courses: [CurriculumCourse(id: SeedIdentity.id(.course, "course"), title: "Course", units: [first, plus])],
            features: FeatureFlags(),
            economy: EconomyConfig(xpPerCorrect: 10, starThresholds: [], dailyGoalOptions: []),
            entitlements: EntitlementsConfig(products: [])
        )
    }
}

/// Test word IDs follow ADR-0003 so fixtures look like real seed content.
func w(_ key: String) -> UUID { SeedIdentity.id(.word, key) }
func l(_ key: String) -> UUID { SeedIdentity.id(.lesson, key) }

func testWord(_ key: String, english: String, roman: String, visual: WordVisual, category: String = "sample") -> LexiconWord {
    LexiconWord(
        id: w(key),
        legacyKey: key,
        categoryKey: category,
        english: english,
        writtenForms: [Contract.WrittenForm(script: .latin, value: roman, verificationStatus: .legacy)],
        audioAssetId: SeedIdentity.id(.asset, "\(key).mp3"),
        visual: visual
    )
}

private extension Array where Element == String {
    var jsonArray: String {
        let quoted = map { "\"\($0)\"" }.joined(separator: ",")
        return "[\(quoted)]"
    }
}
