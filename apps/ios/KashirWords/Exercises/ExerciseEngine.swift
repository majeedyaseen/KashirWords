import Foundation

/// Everything the engine needs to know about the learner, the lesson and this device.
struct ExerciseContext {
    var lesson: CurriculumLesson
    var mode: LearnerMode
    var wordsById: [UUID: LexiconWord]
    /// Words of the lesson's unit: the first choice for wrong answers.
    var unitWords: [LexiconWord]
    /// Lessons already completed, for review challenges.
    var completedLessons: [CurriculumLesson] = []
    var wordStats: [UUID: WordStat] = [:]
    var seed: UInt64
    var quickSeconds = 12
    /// Whether a word's recording can be played on this device right now.
    var canPlay: (LexiconWord) -> Bool = { $0.audioAssetId != nil }
    var now = Date()
}

/// Turns a lesson's configured exercise sequence into playable activities.
///
/// - Pure and deterministic: the same context and seed give the same plan.
/// - Only uses what the content has. A question is made only when every word in it has the face
///   it shows (picture, recording, written form, translation); otherwise the step is skipped and
///   reported.
/// - Lessons without a sequence (the bundled legacy ones), or whose sequence yields nothing for
///   this learner, use `defaultSteps`.
struct ExerciseEngine {
    func makePlan(_ context: ExerciseContext) -> LessonPlan {
        let configured = context.lesson.exerciseSequence
        if !configured.isEmpty {
            var builder = PlanBuilder(context)
            builder.run(configured)
            if !builder.plan.activities.isEmpty { return builder.plan }
            var fallback = defaultPlan(context)
            fallback.skipped = builder.plan.skipped
            return fallback
        }
        return defaultPlan(context)
    }

    private func defaultPlan(_ context: ExerciseContext) -> LessonPlan {
        var builder = PlanBuilder(context)
        builder.run(Self.defaultSteps(for: context))
        builder.addWordBuild()
        // The default recipe is best effort; what it leaves out is not a content problem.
        builder.plan.skipped = []
        return builder.plan
    }

    /// The app's own mix for lessons without a configured sequence.
    static func defaultSteps(for context: ExerciseContext) -> [Contract.ExerciseStep] {
        func step(_ type: Contract.ExerciseType, _ count: Int, choices: Int? = nil) -> Contract.ExerciseStep {
            Contract.ExerciseStep(type: type, questionCount: count, difficulty: "beginner", answerChoiceCount: choices, modes: nil, config: nil)
        }
        let words = context.lesson.wordIds.compactMap { context.wordsById[$0] }
        let count = max(context.lesson.exerciseCount, 1)
        let new = words.filter { context.wordStats[$0.id] == nil }.count
        // New words come in small groups, each followed by practice.
        let firstNew = min(new, 5), laterNew = new - firstNew
        let review = count >= 4 ? 1 : 0
        var first: [Contract.ExerciseStep], second: [Contract.ExerciseStep]

        switch context.mode {
        case .picture:
            let memory = count >= 5 && words.count >= 3 ? 1 : 0
            let matching = count >= 6 ? 1 : 0
            let questions = max(count - memory - matching, 1)
            first = [step(.listenAndIdentify, questions - questions / 2, choices: 3), step(.audioMatching, matching)]
            second = [step(.pictureRecognition, questions / 2, choices: 3), step(.memoryMatching, memory)]
        case .reader:
            let build = count >= 4 ? 1 : 0
            let dragging = count >= 5 ? 1 : 0
            let quick = count >= 6 ? 1 : 0
            let questions = max(count - build - dragging - quick, 1)
            first = [step(.listenAndIdentify, questions - questions / 2, choices: 4), step(.dragDropMatching, dragging)]
            second = [step(.wordRecognition, questions / 2, choices: 4), step(.quickChallenge, quick * 3, choices: 4)]
        }
        let steps = [step(.wordDiscovery, firstNew)] + first + [step(.wordDiscovery, laterNew)] + second + [step(.reviewChallenge, review, choices: context.mode == .picture ? 3 : 4)]
        return steps.filter { $0.questionCount > 0 }
    }

    static func stableSeed(for lessonId: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in lessonId.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash == 0 ? 1 : hash
    }
}

private struct PlanBuilder {
    let context: ExerciseContext
    var plan = LessonPlan()

    private var rng: SeededGenerator
    /// Lesson words in shuffled order, and how often each has been asked.
    private let order: [LexiconWord]
    private var used: [UUID: Int] = [:]
    private var met: Set<UUID>
    /// Discovery steps still ahead; until they are done, only words already met are asked.
    private var discoveriesLeft = 0
    private var stepIndex = 0

    init(_ context: ExerciseContext) {
        self.context = context
        rng = SeededGenerator(seed: context.seed)
        var seen = Set<UUID>()
        order = context.lesson.wordIds.compactMap { seen.insert($0).inserted ? context.wordsById[$0] : nil }.shuffled(using: &rng)
        met = Set(order.map(\.id).filter { context.wordStats[$0] != nil })
    }

    mutating func run(_ steps: [Contract.ExerciseStep]) {
        let playable = steps.filter { $0.applies(to: context.mode) }
        discoveriesLeft = playable.filter { $0.type == .wordDiscovery }.count
        for step in playable {
            let made = activities(for: step)
            if step.type == .wordDiscovery { discoveriesLeft -= 1 }
            plan.activities += made
            // Having nothing to review yet is normal; anything else missing is worth reporting.
            if made.isEmpty, step.type != .reviewChallenge {
                plan.skipped.append(ContentIssue(
                    code: step.type.isSupported ? "exercise_unsupported_by_content" : "unknown_exercise_type",
                    entityId: context.lesson.id,
                    message: "Skipped \(step.type.rawValue) in \(context.lesson.title)"
                ))
            }
            stepIndex += 1
        }
    }

    // MARK: Steps

    private mutating func activities(for step: Contract.ExerciseStep) -> [PlayActivity] {
        let count = min(max(step.questionCount, 1), 20)
        let pictures = context.mode == .picture
        switch step.type {
        case .wordDiscovery:
            return discover(count)

        case .pictureRecognition:
            // Labels are Kashmiri words, or English when the editor asked for translations.
            let translated = step.configString("promptLanguage").map { $0 == "en" || $0.hasPrefix("en-") } ?? false
            return questions(count, step, [(.picture, translated ? .translation : .written(nil))]).map(PlayActivity.choice)

        case .listenAndIdentify:
            let pairs: [(WordFace, WordFace)] = pictures
                ? [(.audio, .picture), (.audio, .written(nil))]
                : [(.audio, .written(nil)), (.audio, .translation), (.audio, .picture)]
            return questions(count, step, pairs, maxReplays: step.configInt("maxReplays").map { max($0, 0) }).map(PlayActivity.choice)

        case .wordRecognition:
            let form = WordFace.written(step.configString("promptScript").map(Contract.Script.init(rawValue:)))
            switch step.configString("direction") {
            case "kashmiriToTranslation":
                return questions(count, step, [(form, .translation)]).map(PlayActivity.choice)
            case "translationToKashmiri":
                return questions(count, step, [(.translation, form)]).map(PlayActivity.choice)
            default:
                if pictures { return questions(count, step, [(form, .picture), (form, .translation)]).map(PlayActivity.choice) }
                return (0..<count).flatMap { index in
                    questions(1, step, [index.isMultiple(of: 2) ? (form, .translation) : (.translation, form)], offset: index)
                }.map(PlayActivity.choice)
            }

        case .audioMatching:
            return boards(count, step, token: .audio, targets: pictures ? [.picture, .written(nil), .translation] : [.written(nil), .translation, .picture])

        case .dragDropMatching:
            return boards(count, step, token: .written(nil), targets: pictures ? [.picture, .translation] : [.translation, .picture])

        case .memoryMatching:
            return (0..<count).compactMap { index in
                let other: [WordFace] = pictures ? [.picture, .translation] : [.translation, .picture]
                return memory(index, pairs: min(max(step.configInt("pairCount") ?? 3, 2), 8), faces: other).map(PlayActivity.memory)
            }

        case .quickChallenge:
            let mix: [[(WordFace, WordFace)]] = pictures
                ? [[(.audio, .picture), (.picture, .written(nil))], [(.picture, .written(nil)), (.audio, .picture)]]
                : [[(.audio, .written(nil)), (.written(nil), .translation)], [(.written(nil), .translation), (.translation, .written(nil))]]
            let rounds = (0..<count).flatMap { questions(1, step, mix[$0 % mix.count], offset: $0) }
            guard !rounds.isEmpty else { return [] }
            var seconds: Int? = min(max(context.quickSeconds, 8), 60)
            if let limit = step.configValue("timeLimitSeconds") {
                seconds = limit == .null ? nil : step.configInt("timeLimitSeconds").map { min(max($0, 5), 60) } ?? seconds
            }
            return [.quick(QuickChallenge(id: id("quick"), rounds: rounds, seconds: seconds))]

        case .reviewChallenge:
            let pairs: [(WordFace, WordFace)] = pictures
                ? [(.audio, .picture), (.picture, .written(nil))]
                : [(.written(nil), .translation), (.audio, .written(nil))]
            return reviewWords(count, step).enumerated().compactMap { index, word in
                question(word, step, pairs, offset: index, review: true).map(PlayActivity.choice)
            }

        case .unsupported:
            return []
        }
    }

    private mutating func discover(_ count: Int) -> [PlayActivity] {
        let candidates = order.filter { !met.contains($0.id) } + order.filter { met.contains($0.id) }
        let words = candidates.filter { shows($0, .written(nil)) && (shows($0, .audio) || shows($0, .picture)) }.prefix(count)
        met.formUnion(words.map(\.id))
        return words.map { .discover(WordDiscovery(id: id("discover#\($0.id)"), word: $0)) }
    }

    private mutating func questions(
        _ count: Int, _ step: Contract.ExerciseStep, _ faces: [(WordFace, WordFace)], offset: Int = 0, maxReplays: Int? = nil
    ) -> [ChoiceQuestion] {
        (0..<count).compactMap { index in
            for pair in faces {
                for word in nextWords(showing: [pair.0]) {
                    if var made = question(word, step, [pair], offset: offset + index) {
                        used[word.id, default: 0] += 1
                        made.maxReplays = maxReplays
                        return made
                    }
                }
            }
            return nil
        }
    }

    private mutating func question(
        _ word: LexiconWord, _ step: Contract.ExerciseStep, _ faces: [(WordFace, WordFace)], offset: Int, review: Bool = false
    ) -> ChoiceQuestion? {
        for (prompt, answer) in faces where shows(word, prompt) && shows(word, answer) {
            let others = distractors(for: word, answer: answer, limit: step.choiceCount - 1)
            guard !others.isEmpty else { continue }
            return ChoiceQuestion(
                id: id("\(offset)#\(step.type.rawValue)#\(word.id)"), type: step.type, word: word,
                prompt: prompt, answer: answer, choices: ([word] + others).shuffled(using: &rng), isReview: review
            )
        }
        return nil
    }

    private mutating func boards(_ count: Int, _ step: Contract.ExerciseStep, token: WordFace, targets: [WordFace]) -> [PlayActivity] {
        let pairs = min(max(step.configInt("pairCount") ?? 3, 2), 6)
        return (0..<count).compactMap { index in
            for target in targets {
                let words = group(pairs, showing: [token, target])
                guard words.count >= 2 else { continue }
                return .match(MatchingBoard(
                    id: id("\(index)#\(step.type.rawValue)"), type: step.type, tokenFace: token, targetFace: target,
                    tokens: words.shuffled(using: &rng), targets: words.shuffled(using: &rng)
                ))
            }
            return nil
        }
    }

    private mutating func memory(_ index: Int, pairs: Int, faces: [WordFace]) -> MemoryChallenge? {
        for face in faces {
            let words = group(pairs, showing: [.written(nil), face])
            guard words.count >= 2 else { continue }
            let cards = words.flatMap { word in
                [MemoryCard(id: "\(word.id)#a", word: word, face: face), MemoryCard(id: "\(word.id)#b", word: word, face: .written(nil))]
            }
            return MemoryChallenge(id: id("\(index)#memory"), cards: cards.shuffled(using: &rng))
        }
        return nil
    }

    private mutating func reviewWords(_ count: Int, _ step: Contract.ExerciseStep) -> [LexiconWord] {
        let sources = step.configUUIDs("sourceLessonIds")
        var seen = Set(order.map(\.id))
        let pool = context.completedLessons
            .filter { sources?.contains($0.id) ?? true }
            .flatMap(\.wordIds)
            .compactMap { seen.insert($0).inserted ? context.wordsById[$0] : nil }
            .shuffled(using: &rng)
        let preferWeak = step.configValue("weakWordsOnly") == .bool(true)
        func rank(_ word: LexiconWord) -> Int {
            guard let stat = context.wordStats[word.id] else { return 2 }
            if preferWeak { return stat.incorrect > 0 ? 0 : 1 }
            return stat.dueDate.map { $0 <= context.now } ?? false ? 0 : 1
        }
        return Array(stableSort(pool, by: rank).prefix(count))
    }

    /// V2's word building: only for default lessons in Words mode, and only for single short words.
    mutating func addWordBuild() {
        guard context.mode == .reader, context.lesson.exerciseCount >= 4 else { return }
        guard let word = order.first(where: { RomanTiles.solution(for: $0.kashmiriRoman) != nil }),
              let solution = RomanTiles.solution(for: word.kashmiriRoman) else { return }
        var extras: [String] = []
        for other in context.unitWords where other.id != word.id {
            for chunk in RomanTiles.solution(for: other.kashmiriRoman) ?? [] where extras.count < 2 && !solution.contains(chunk) && !extras.contains(chunk) {
                extras.append(chunk)
            }
        }
        let tiles = (solution + extras).enumerated().map { BuildTile(id: "\(context.lesson.seedKey)#tile#\($0)#\($1)", text: $1) }
        let activity = PlayActivity.build(WordBuildChallenge(
            id: "\(context.lesson.seedKey)#build", word: word, solution: solution, tiles: tiles.shuffled(using: &rng)
        ))
        let end = plan.activities.firstIndex { $0.type == .quickChallenge || $0.type == .reviewChallenge } ?? plan.activities.count
        plan.activities.insert(activity, at: end)
    }

    // MARK: Choosing words

    private func shows(_ word: LexiconWord, _ face: WordFace) -> Bool {
        switch face {
        case .picture: return word.visual != nil
        case .audio: return word.audioAssetId != nil && context.canPlay(word)
        case .written, .translation: return word.text(for: face) != nil
        }
    }

    /// Lesson words that can show `faces`, least asked first.
    private func nextWords(showing faces: [WordFace]) -> [LexiconWord] {
        let able = order.filter { word in faces.allSatisfy { shows(word, $0) } }
        let familiar = able.filter { met.contains($0.id) }
        return stableSort(discoveriesLeft > 0 && !familiar.isEmpty ? familiar : able) { used[$0.id] ?? 0 }
    }

    /// Words for one board. None may be mistaken for another.
    private mutating func group(_ count: Int, showing faces: [WordFace]) -> [LexiconWord] {
        var picked: [LexiconWord] = []
        for word in nextWords(showing: faces) where picked.count < count && picked.allSatisfy({ !Self.confusable($0, word) }) {
            picked.append(word)
        }
        if picked.count >= 2 { picked.forEach { used[$0.id, default: 0] += 1 } }
        return picked
    }

    /// Wrong answers from the same unit, then from the rest of the lexicon. Never one that could
    /// also be right.
    private mutating func distractors(for word: LexiconWord, answer: WordFace, limit: Int) -> [LexiconWord] {
        let unit = context.unitWords.shuffled(using: &rng)
        let near = Set(unit.map(\.id))
        let rest = context.wordsById.values.filter { !near.contains($0.id) }.sorted { $0.id.uuidString < $1.id.uuidString }.shuffled(using: &rng)
        var picked: [LexiconWord] = []
        for other in unit + rest {
            if picked.count == limit { break }
            guard shows(other, answer), !Self.confusable(word, other), picked.allSatisfy({ !Self.confusable($0, other) }) else { continue }
            picked.append(other)
        }
        return picked
    }

    /// Same word, or two words a learner could not tell apart by translation, spelling or picture.
    static func confusable(_ a: LexiconWord, _ b: LexiconWord) -> Bool {
        if a.id == b.id || a.english.caseInsensitiveCompare(b.english) == .orderedSame { return true }
        if let first = a.visual, first == b.visual { return true }
        return a.writtenForms.contains { form in
            b.writtenForm(form.script).map { $0.caseInsensitiveCompare(form.value) == .orderedSame } ?? false
        }
    }

    private func stableSort(_ words: [LexiconWord], by rank: (LexiconWord) -> Int) -> [LexiconWord] {
        words.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    private func id(_ suffix: String) -> String { "\(context.lesson.seedKey)#\(stepIndex)#\(suffix)" }
}
