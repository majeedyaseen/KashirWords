import XCTest
@testable import KashirWords

/// The data-driven exercise engine: what it makes, and what it refuses to make.
final class ExerciseEngineTests: XCTestCase {
    private let names = ["a", "b", "c", "d", "e", "f"]
    private var words: [LexiconWord] {
        names.map { testWord($0, english: "English \($0)", roman: "Word\($0)", visual: WordVisual(kind: .emoji, value: $0)) }
    }

    private func step(_ type: Contract.ExerciseType, _ count: Int = 2, difficulty: String = "beginner", choices: Int? = nil,
                      modes: [String]? = nil, config: [String: JSONValue]? = nil) -> Contract.ExerciseStep {
        .init(type: type, questionCount: count, difficulty: difficulty, answerChoiceCount: choices, modes: modes, config: config.map(JSONValue.object))
    }

    private func plan(_ steps: [Contract.ExerciseStep], mode: LearnerMode = .picture, lessonWords: [LexiconWord]? = nil,
                      lexicon: [LexiconWord]? = nil, seed: UInt64 = 7, edit: (inout ExerciseContext) -> Void = { _ in }) -> LessonPlan {
        let all = lexicon ?? words
        let lesson = CurriculumLesson(id: l("sample"), title: "Sample", wordIds: (lessonWords ?? Array(all.prefix(4))).map(\.id),
                                      exerciseCount: 6, exerciseSequence: steps)
        var context = ExerciseContext(lesson: lesson, mode: mode, wordsById: Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }),
                                      unitWords: all, seed: seed)
        edit(&context)
        return ExerciseEngine().makePlan(context)
    }

    private func questions(_ plan: LessonPlan) -> [ChoiceQuestion] {
        plan.activities.flatMap { activity -> [ChoiceQuestion] in
            switch activity {
            case .choice(let question): return [question]
            case .quick(let quick): return quick.rounds
            default: return []
            }
        }
    }

    private func check(_ question: ChoiceQuestion, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(question.choices.filter { question.isCorrect($0.id) }.count, 1, "exactly one right answer", file: file, line: line)
        XCTAssertEqual(Set(question.choices.map(\.id)).count, question.choices.count, file: file, line: line)
        XCTAssertGreaterThanOrEqual(question.choices.count, 2, file: file, line: line)
        XCTAssertNotEqual(question.prompt, question.answer, file: file, line: line)
    }

    // MARK: Every type, both modes

    func testEveryContractTypeIsPlayableInBothModes() {
        let old = CurriculumLesson(id: l("old"), title: "Old", wordIds: [w("e"), w("f")], exerciseCount: 2)
        for type in Contract.ExerciseType.known {
            for mode in LearnerMode.allCases {
                let made = plan([step(type)], mode: mode) { $0.completedLessons = [old] }
                XCTAssertFalse(made.activities.isEmpty, "\(type) \(mode)")
                XCTAssertTrue(made.skipped.isEmpty, "\(type) \(mode)")
                XCTAssertTrue(made.activities.allSatisfy { $0.type == type }, "\(type) \(mode)")
                XCTAssertEqual(made.activities.count, type == .quickChallenge ? 1 : 2, "\(type) \(mode)")
                XCTAssertEqual(Set(made.activities.map(\.id)).count, made.activities.count)
                questions(made).forEach { check($0) }
            }
        }
    }

    func testModesPrioritisePicturesOrWrittenWords() {
        XCTAssertTrue(questions(plan([step(.listenAndIdentify, 4)])).allSatisfy { $0.prompt == .audio && $0.answer == .picture })
        XCTAssertTrue(questions(plan([step(.listenAndIdentify, 4)], mode: .reader)).allSatisfy { $0.prompt == .audio && $0.answer == .written(nil) })
        guard case .match(let pictures)? = plan([step(.dragDropMatching, 1)]).activities.first,
              case .match(let meanings)? = plan([step(.dragDropMatching, 1)], mode: .reader).activities.first else { return XCTFail("no boards") }
        XCTAssertEqual(pictures.targetFace, .picture)
        XCTAssertEqual(meanings.targetFace, .translation)
        XCTAssertEqual(Set(pictures.tokens.map(\.id)), Set(pictures.targets.map(\.id)))
    }

    func testTheSameSeedGivesTheSamePlan() {
        let steps = Contract.ExerciseType.known.map { step($0) }
        XCTAssertEqual(plan(steps), plan(steps))
        XCTAssertNotEqual(plan(steps, seed: 7), plan(steps, seed: 8))
        XCTAssertEqual(ExerciseEngine.stableSeed(for: "vegetables-1"), ExerciseEngine.stableSeed(for: "vegetables-1"))
    }

    // MARK: Configuration

    func testStepsOnlyRunInTheirModes() {
        let steps = [step(.pictureRecognition, 1, modes: ["pictures"]), step(.wordRecognition, 1, modes: ["words"]), step(.listenAndIdentify, 1, modes: [])]
        XCTAssertEqual(plan(steps).activities.map(\.type), [.pictureRecognition, .listenAndIdentify])
        let reader = plan(steps, mode: .reader)
        XCTAssertEqual(reader.activities.map(\.type), [.wordRecognition, .listenAndIdentify])
        XCTAssertTrue(reader.skipped.isEmpty, "a step for the other mode is not a problem")
    }

    func testAnswerCountComesFromTheStepThenItsDifficulty() {
        func count(_ step: Contract.ExerciseStep) -> Int? { questions(plan([step])).first?.choices.count }
        XCTAssertEqual(count(step(.pictureRecognition)), 3)
        XCTAssertEqual(count(step(.pictureRecognition, difficulty: "intermediate")), 4)
        XCTAssertEqual(count(step(.pictureRecognition, difficulty: "advanced")), 5)
        XCTAssertEqual(count(step(.pictureRecognition, difficulty: "someday")), 3)
        XCTAssertEqual(count(step(.pictureRecognition, choices: 6)), 6)
        XCTAssertEqual(count(step(.pictureRecognition, choices: 99)), 6)
    }

    func testTypeOptionsAreHonoured() {
        guard case .memory(let memory)? = plan([step(.memoryMatching, 1, config: ["pairCount": .number(4)])]).activities.first,
              case .match(let board)? = plan([step(.audioMatching, 1, config: ["pairCount": .number(2)])]).activities.first else { return XCTFail("no boards") }
        XCTAssertEqual(memory.pairCount, 4)
        XCTAssertEqual(board.tokens.count, 2)
        XCTAssertEqual(questions(plan([step(.listenAndIdentify, config: ["maxReplays": .number(3)])])).first?.maxReplays, 3)
        XCTAssertNil(questions(plan([step(.listenAndIdentify)])).first?.maxReplays)
        XCTAssertEqual(questions(plan([step(.pictureRecognition, config: ["promptLanguage": .string("en")])])).first?.answer, .translation)

        func quick(_ config: [String: JSONValue]?) -> QuickChallenge? {
            if case .quick(let quick)? = plan([step(.quickChallenge, 3, config: config)]).activities.first { return quick } else { return nil }
        }
        XCTAssertEqual(quick(nil)?.seconds, 12)
        XCTAssertEqual(quick(nil)?.rounds.count, 3)
        XCTAssertEqual(quick(["timeLimitSeconds": .number(20)])?.seconds, 20)
        XCTAssertEqual(quick(["timeLimitSeconds": .number(1)])?.seconds, 5)
        XCTAssertNil(quick(["timeLimitSeconds": .null])?.seconds, "null means untimed")
        XCTAssertEqual(quick(["timeLimitSeconds": .string("soon")])?.seconds, 12, "a bad value is ignored")
    }

    func testWordRecognitionDirectionAndScript() {
        var both = words
        both[0].writtenForms.append(.init(script: .arabic, value: "script-a", verificationStatus: .verified))
        both[1].writtenForms.append(.init(script: .arabic, value: "script-b", verificationStatus: .unverified))
        let made = questions(plan([step(.wordRecognition, 3, config: ["promptScript": .string("Arab"), "direction": .string("kashmiriToTranslation")])],
                                  mode: .reader, lexicon: both))
        XCTAssertEqual(made.count, 3)
        XCTAssertTrue(made.allSatisfy { $0.word.id == w("a") && $0.prompt == .written(.arabic) && $0.answer == .translation },
                      "words without a verified form in that script are left out")
        XCTAssertEqual(made[0].word.text(for: made[0].prompt), "script-a")
        let back = questions(plan([step(.wordRecognition, config: ["direction": .string("translationToKashmiri")])], mode: .reader))
        XCTAssertTrue(back.allSatisfy { $0.prompt == .translation && $0.answer == .written(nil) })
        XCTAssertEqual(questions(plan([step(.wordRecognition, 4)], mode: .reader)).map(\.answer), [.translation, .written(nil), .translation, .written(nil)])
    }

    // MARK: Unknown types and missing content

    func testUnknownTypesAreSkippedAndReported() {
        let made = plan([step(.unsupported("rhymeTime")), step(.pictureRecognition, 1)])
        XCTAssertEqual(made.activities.map(\.type), [.pictureRecognition])
        XCTAssertEqual(made.skipped.map(\.code), ["unknown_exercise_type"])
        let only = plan([step(.unsupported("rhymeTime"))])
        XCTAssertFalse(only.activities.isEmpty, "a lesson of unknown types falls back to the default mix")
        XCTAssertEqual(only.skipped.map(\.code), ["unknown_exercise_type"])
    }

    func testMissingPicturesOrRecordingsNeverReachALearner() {
        var silent = words
        for index in silent.indices { silent[index].audioAssetId = nil }
        for mode in LearnerMode.allCases {
            let made = plan([step(.listenAndIdentify), step(.audioMatching), step(.wordRecognition)], mode: mode, lexicon: silent)
            XCTAssertEqual(Set(made.activities.map(\.type)), [.wordRecognition])
            XCTAssertEqual(made.skipped.map(\.code), ["exercise_unsupported_by_content", "exercise_unsupported_by_content"])
        }
        // A recording that is known but not on this device counts as missing.
        XCTAssertEqual(plan([step(.listenAndIdentify), step(.pictureRecognition)]) { $0.canPlay = { _ in false } }.activities.map(\.type),
                       [.pictureRecognition, .pictureRecognition])

        var plain = words
        for index in plain.indices { plain[index].visual = nil }
        let noPictures = plan([step(.pictureRecognition), step(.dragDropMatching, 1), step(.memoryMatching, 1), step(.listenAndIdentify)], lexicon: plain)
        XCTAssertEqual(noPictures.activities.map(\.type), [.dragDropMatching, .memoryMatching, .listenAndIdentify, .listenAndIdentify])
        XCTAssertEqual(noPictures.skipped.count, 1)
        XCTAssertTrue(questions(noPictures).allSatisfy { $0.answer != .picture && $0.prompt != .picture })
    }

    func testAnswersThatCouldAlsoBeRightAreNeverOffered() {
        var twins = words
        twins[1].english = twins[0].english
        twins[2].visual = twins[0].visual
        twins[3].writtenForms = twins[0].writtenForms
        for seed in 1...20 as ClosedRange<UInt64> {
            let made = plan(Contract.ExerciseType.known.map { step($0, 2, choices: 6) }, lessonWords: [twins[0], twins[4]], lexicon: twins, seed: seed)
            for question in questions(made) where question.word.id == w("a") {
                XCTAssertTrue(Set(question.choices.map(\.id)).isDisjoint(with: [w("b"), w("c"), w("d")]))
            }
        }
    }

    func testTinyLessons() {
        // One word, nothing to compare it with: it can be met, not quizzed.
        let alone = plan(Contract.ExerciseType.known.map { step($0) }, lexicon: [words[0]])
        XCTAssertEqual(alone.activities.map(\.type), [.wordDiscovery])
        let two = plan([step(.memoryMatching, 1), step(.audioMatching, 1)], lessonWords: Array(words.prefix(2)))
        XCTAssertEqual(two.activities.count, 2)
        XCTAssertTrue(plan([], lexicon: []).activities.isEmpty)
    }

    // MARK: Order of learning

    func testNewWordsAreMetBeforeTheyAreAsked() {
        let steps = [step(.wordDiscovery, 2), step(.pictureRecognition, 3), step(.wordDiscovery, 2), step(.listenAndIdentify, 4)]
        for seed in 1...20 as ClosedRange<UInt64> {
            var met = Set<UUID>()
            for activity in plan(steps, seed: seed).activities {
                if case .discover(let item) = activity { XCTAssertTrue(met.insert(item.word.id).inserted) }
                if case .choice(let question) = activity { XCTAssertTrue(met.contains(question.word.id)) }
            }
            XCTAssertEqual(met.count, 4)
        }
    }

    func testReviewUsesOnlyWordsFromCompletedLessons() {
        let old = CurriculumLesson(id: l("old"), title: "Old", wordIds: [w("a"), w("e"), w("f")], exerciseCount: 3)
        XCTAssertTrue(plan([step(.reviewChallenge), step(.pictureRecognition, 1)]).activities.allSatisfy { $0.type != .reviewChallenge })
        XCTAssertTrue(plan([step(.reviewChallenge), step(.pictureRecognition, 1)]).skipped.isEmpty, "nothing to review yet is normal")

        let made = questions(plan([step(.reviewChallenge, 5)]) { $0.completedLessons = [old] })
        XCTAssertEqual(Set(made.map(\.word.id)), [w("e"), w("f")], "not this lesson's own words")
        XCTAssertTrue(made.allSatisfy(\.isReview))

        let weak = questions(plan([step(.reviewChallenge, 1, config: ["weakWordsOnly": .bool(true)])]) {
            $0.completedLessons = [old]
            $0.wordStats = [w("e"): WordStat(correct: 3, incorrect: 0, dueDate: .distantPast), w("f"): WordStat(correct: 1, incorrect: 2, dueDate: .distantFuture)]
        })
        XCTAssertEqual(weak.map(\.word.id), [w("f")])
        let elsewhere = plan([step(.reviewChallenge, 1, config: ["sourceLessonIds": .array([.string(UUID().uuidString)])]), step(.wordDiscovery, 1)]) { $0.completedLessons = [old] }
        XCTAssertEqual(elsewhere.activities.map(\.type), [.wordDiscovery])
    }

    // MARK: Bundled lessons

    @MainActor func testEveryBundledLessonPlaysToTheEndInBothModes() throws {
        let content = try LegacyContentSource().load(bundle: .main)
        let locator = BundleAssetLocator(bundle: .main, content: content)
        let finished = content.allLessons
        for unit in content.courses[0].units {
            for lesson in unit.lessons {
                for mode in LearnerMode.allCases {
                    let made = ExerciseEngine().makePlan(ExerciseContext(
                        lesson: lesson, mode: mode, wordsById: content.wordsById, unitWords: content.words(in: unit),
                        completedLessons: finished.filter { $0.id != lesson.id }, seed: ExerciseEngine.stableSeed(for: lesson.seedKey),
                        canPlay: { $0.audioAssetId.flatMap(locator.localURL(for:)) != nil }
                    ))
                    XCTAssertTrue(made.activities.flatMap(\.words).allSatisfy { content.wordsById[$0.id] == $0 }, "only lexicon words")
                    let met = made.activities.compactMap { if case .discover(let item) = $0 { return item.word.id } else { return nil } }
                    XCTAssertEqual(Set(met), Set(lesson.wordIds), "every word of \(lesson.title) is taught")
                    XCTAssertGreaterThanOrEqual(Set(made.activities.map(\.type)).count, 4, "\(lesson.title) \(mode)")
                    questions(made).forEach { check($0) }

                    let model = LessonPlayModel(plan: made)
                    var steps = 0
                    repeat { model.solve(); steps += 1 } while !model.advance() && steps < 100
                    XCTAssertLessThan(steps, 100)
                    XCTAssertTrue(model.answers.allSatisfy(\.correct))
                    XCTAssertGreaterThanOrEqual(model.answers.count, lesson.exerciseCount)
                }
            }
        }
    }

    func testRomanTilesOnlyUseReliableSingleWords() {
        XCTAssertEqual(RomanTiles.solution(for: "Boi"), ["B", "o", "i"])
        XCTAssertEqual(RomanTiles.solution(for: "Vaangan"), ["Va", "an", "gan"])
        XCTAssertNil(RomanTiles.solution(for: "Zi"))
        XCTAssertNil(RomanTiles.solution(for: "Shimla Marchivangun"))
    }
}

/// Correct and incorrect play for every kind of exercise.
@MainActor
final class LessonPlayModelTests: XCTestCase {
    private let a = testWord("a", english: "A", roman: "Boi", visual: WordVisual(kind: .emoji, value: "a"))
    private let b = testWord("b", english: "B", roman: "Moul", visual: WordVisual(kind: .emoji, value: "b"))

    private func model(_ activities: PlayActivity...) -> LessonPlayModel { LessonPlayModel(plan: LessonPlan(activities: activities)) }

    private func question(_ type: Contract.ExerciseType, _ prompt: WordFace, _ answer: WordFace, review: Bool = false) -> ChoiceQuestion {
        ChoiceQuestion(id: UUID().uuidString, type: type, word: a, prompt: prompt, answer: answer, choices: [b, a], isReview: review)
    }

    func testAPageSaysItsWordUnlessThatIsTheAnswer() {
        let faces: [(WordFace, WordFace, Bool)] = [
            (.audio, .picture, true), (.written(nil), .picture, true), (.written(nil), .translation, true),
            (.picture, .written(nil), false), (.translation, .written(nil), false)
        ]
        for (prompt, answer, speaks) in faces {
            let shown = question(.wordRecognition, prompt, answer)
            XCTAssertEqual(model(.choice(shown)).wordSpokenOnArrival?.id, speaks ? shown.word.id : nil, "\(prompt) to \(answer)")
        }
    }

    func testChoicesInBothModes() {
        let faces: [(Contract.ExerciseType, WordFace, WordFace)] = [
            (.pictureRecognition, .picture, .written(nil)), (.listenAndIdentify, .audio, .picture), (.listenAndIdentify, .audio, .written(nil)),
            (.wordRecognition, .written(nil), .translation), (.wordRecognition, .translation, .written(nil)), (.reviewChallenge, .written(nil), .picture)
        ]
        for (type, prompt, answer) in faces {
            let review = type == .reviewChallenge
            let right = model(.choice(question(type, prompt, answer, review: review)))
            XCTAssertFalse(right.advance(), "cannot skip an open question")
            right.choose(UUID())
            XCTAssertFalse(right.settled, "only offered answers count")
            right.choose(a.id)
            XCTAssertEqual(right.feedback, .correct)
            right.choose(b.id)
            XCTAssertEqual(right.answers, [LessonAnswer(wordId: a.id, correct: true, isReview: review, exercise: type)], "the first answer stands")
            XCTAssertTrue(right.advance())

            let wrong = model(.choice(question(type, prompt, answer, review: review)))
            wrong.choose(b.id)
            XCTAssertEqual(wrong.feedback, .notQuite)
            XCTAssertEqual(wrong.answers, [LessonAnswer(wordId: a.id, correct: false, isReview: review, exercise: type)], "the miss belongs to the word asked")
        }
    }

    func testMatchingScoresEachWord() {
        for face in [WordFace.audio, .written(nil)] {
            let board = MatchingBoard(id: "m", type: face == .audio ? .audioMatching : .dragDropMatching, tokenFace: face, targetFace: .picture, tokens: [a, b], targets: [b, a])
            let play = model(.match(board))
            XCTAssertFalse(play.match(token: a.id, target: b.id))
            XCTAssertEqual(play.feedback, .tryAgain)
            XCTAssertFalse(play.settled, "a miss never ends the board")
            XCTAssertTrue(play.match(token: a.id, target: a.id))
            XCTAssertFalse(play.match(token: b.id, target: a.id), "a filled place is closed")
            XCTAssertTrue(play.match(token: b.id, target: b.id))
            XCTAssertEqual(play.answers, [LessonAnswer(wordId: a.id, correct: false, exercise: board.type), LessonAnswer(wordId: b.id, correct: true, exercise: board.type)])
            XCTAssertEqual(play.feedback, .finished)
        }
    }

    func testMemoryForgivesExploringButNotForgetting() {
        let cards = [a, b].flatMap { [MemoryCard(id: "\($0.english)1", word: $0, face: .picture), MemoryCard(id: "\($0.english)2", word: $0, face: .written(nil))] }
        let perfect = model(.memory(MemoryChallenge(id: "m", cards: cards)))
        ["A1", "A2", "B1", "B2"].forEach(perfect.flip)
        XCTAssertTrue(perfect.settled && perfect.memoryPerfect)
        XCTAssertEqual(perfect.answers.map(\.correct), [true, true])

        let exploring = model(.memory(MemoryChallenge(id: "m", cards: cards)))
        exploring.flip("A1"); exploring.flip("B1")
        XCTAssertTrue(exploring.hasOpenMismatch)
        exploring.flip("A2")
        XCTAssertEqual(exploring.faceUp, ["A1", "B1"], "two cards at a time")
        exploring.turnBackMismatch()
        ["A1", "A2", "B1", "B2"].forEach(exploring.flip)
        XCTAssertEqual(exploring.answers.map(\.correct), [true, true])
        XCTAssertFalse(exploring.memoryPerfect)

        let forgetting = model(.memory(MemoryChallenge(id: "m", cards: cards)))
        forgetting.flip("A2"); forgetting.flip("B1"); forgetting.turnBackMismatch()
        forgetting.flip("A1"); forgetting.flip("B2"); forgetting.turnBackMismatch()
        ["A1", "A2", "B1", "B2"].forEach(forgetting.flip)
        XCTAssertEqual(forgetting.answers, [LessonAnswer(wordId: a.id, correct: false, exercise: .memoryMatching), LessonAnswer(wordId: b.id, correct: true, exercise: .memoryMatching)])
    }

    func testWordBuilding() {
        func fresh() -> (LessonPlayModel, [BuildTile]) {
            let tiles = ["o", "B", "i"].map { BuildTile(id: $0, text: $0) }
            return (model(.build(WordBuildChallenge(id: "b", word: a, solution: ["B", "o", "i"], tiles: tiles))), tiles)
        }
        let (right, tiles) = fresh()
        right.place(tiles[0]); right.removeLastTile()
        [tiles[1], tiles[0], tiles[2]].forEach(right.place)
        XCTAssertEqual(right.answers.map(\.correct), [true])

        let (slow, _) = fresh()
        tiles.forEach(slow.place)
        XCTAssertEqual(slow.feedback, .tryAgain)
        XCTAssertTrue(slow.placed.isEmpty && !slow.settled)
        [tiles[1], tiles[0], tiles[2]].forEach(slow.place)
        XCTAssertEqual(slow.answers.map(\.correct), [false])

        let (shown, _) = fresh()
        shown.revealWord()
        XCTAssertEqual(shown.placed.map(\.text), ["B", "o", "i"])
        XCTAssertEqual(shown.answers.map(\.correct), [false])
    }

    func testQuickRoundsAndTheClock() {
        let play = model(.quick(QuickChallenge(id: "q", rounds: [question(.quickChallenge, .audio, .picture), question(.quickChallenge, .picture, .written(nil))], seconds: 5)))
        XCTAssertFalse(play.isLast)
        play.timeRanOut()
        XCTAssertTrue(play.ranOutOfTime)
        XCTAssertFalse(play.advance())
        XCTAssertEqual(play.quickIndex, 1)
        XCTAssertFalse(play.settled || play.ranOutOfTime)
        play.choose(a.id)
        play.timeRanOut()
        XCTAssertEqual(play.answers.map(\.correct), [false, true], "the clock cannot undo an answer")
        XCTAssertTrue(play.advance())
    }

    func testDiscoveryIsNotScored() {
        let play = model(.discover(WordDiscovery(id: "d", word: a)), .choice(question(.pictureRecognition, .picture, .written(nil))))
        XCTAssertTrue(play.settled)
        XCTAssertFalse(play.advance())
        XCTAssertTrue(play.answers.isEmpty)
        XCTAssertFalse(play.settled)
        XCTAssertEqual(play.progress, 0.5)
    }
}

@MainActor
private extension LessonPlayModel {
    /// Answers whatever is on screen correctly.
    func solve() {
        switch activity {
        case .choice, .quick: if let question { choose(question.word.id) }
        case .match(let board): board.tokens.forEach { match(token: $0.id, target: $0.id) }
        case .memory(let challenge): challenge.cards.sorted { $0.id < $1.id }.forEach { flip($0.id) }
        case .build(let challenge):
            for piece in challenge.solution {
                if let tile = challenge.tiles.first(where: { $0.text == piece && !placed.contains($0) }) { place(tile) }
            }
        case .discover, nil: break
        }
    }
}
