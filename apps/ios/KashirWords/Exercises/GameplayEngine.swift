import Foundation

extension ExerciseKind {
    var choiceCount: Int {
        switch self {
        case .listenChooseVisual, .visualChooseRoman, .romanChooseVisual:
            return 3
        case .listenChooseRoman, .romanChooseEnglish:
            return 4
        }
    }
}

struct BuildTile: Identifiable, Equatable, Hashable {
    var id: String
    var text: String
}

struct MemoryCard: Identifiable, Equatable, Hashable {
    var id: String
    var word: LexiconWord
    var showsPicture: Bool

    var wordId: UUID { word.id }
}

struct MemoryChallenge: Identifiable, Equatable {
    var id: String
    var cards: [MemoryCard]
}

struct WordBuildChallenge: Identifiable, Equatable {
    var id: String
    var word: LexiconWord
    var solution: [String]
    var tiles: [BuildTile]
}

struct QuickChallenge: Identifiable, Equatable {
    var id: String
    var rounds: [Exercise]
    var seconds: Int
}

enum PlayActivity: Identifiable, Equatable {
    case choice(Exercise, review: Bool)
    case memory(MemoryChallenge)
    case build(WordBuildChallenge)
    case quick(QuickChallenge)

    var id: String {
        switch self {
        case .choice(let exercise, _):
            return exercise.id
        case .memory(let challenge):
            return challenge.id
        case .build(let challenge):
            return challenge.id
        case .quick(let challenge):
            return challenge.id
        }
    }

    var referencedWordIds: [UUID] {
        switch self {
        case .choice(let exercise, _):
            return [exercise.prompt.id] + exercise.choices.map(\.id)
        case .memory(let challenge):
            return challenge.cards.map(\.wordId)
        case .build(let challenge):
            return [challenge.word.id]
        case .quick(let challenge):
            return challenge.rounds.flatMap { [$0.prompt.id] + $0.choices.map(\.id) }
        }
    }
}

enum RomanTiles {
    /// Letter or chunk tiles only when the roman form is a single reliable token.
    static func solution(for roman: String) -> [String]? {
        let trimmed = roman.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }) else { return nil }
        let chars = Array(trimmed)
        guard (3...8).contains(chars.count) else { return nil }
        if chars.count <= 4 {
            return chars.map { String($0) }
        }
        var parts: [String] = []
        var index = 0
        while index < chars.count {
            let remain = chars.count - index
            if remain == 3 {
                parts.append(String(chars[index...]))
                break
            }
            let take = min(2, remain)
            let end = index + take
            parts.append(String(chars[index..<end]))
            index = end
        }
        return parts.count >= 2 ? parts : nil
    }
}

enum AnswerCheck {
    static func choice(selectedId: UUID, exercise: Exercise) -> Bool {
        selectedId == exercise.correctWordId
    }

    static func build(placed: [String], solution: [String]) -> Bool {
        placed == solution
    }
}

struct LessonComposer {
    func makeActivities(
        lesson: CurriculumLesson,
        wordsById: [UUID: LexiconWord],
        distractorPool: [LexiconWord],
        mode: LearnerMode,
        reviewWords: [LexiconWord],
        seed: UInt64,
        quickSeconds: Int
    ) -> [PlayActivity] {
        let prompts = lesson.wordIds.compactMap { wordsById[$0] }
        guard !prompts.isEmpty else { return [] }

        var rng = SeededGenerator(seed: seed)
        var order = prompts
        order.shuffle(using: &rng)

        let count = max(lesson.exerciseCount, 1)
        let buildWord = mode == .reader ? order.first { RomanTiles.solution(for: $0.kashmiriRoman) != nil } : nil
        let useBuild = buildWord != nil && count >= 4
        let useMemory = mode == .picture && prompts.count >= 3 && count >= 5
        let useQuick = mode == .reader && count >= 6
        let reserved = (useBuild ? 1 : 0) + (useMemory ? 1 : 0) + (useQuick ? 1 : 0)
        let choiceCount = max(count - reserved, 1)

        var activities: [PlayActivity] = []
        for index in 0..<choiceCount {
            let prompt = order[index % order.count]
            let kind = kind(for: mode, index: index)
            let exercise = makeExercise(
                lessonID: lesson.seedKey,
                index: index,
                kind: kind,
                prompt: prompt,
                pool: distractorPool,
                rng: &rng
            )
            activities.append(.choice(exercise, review: false))
        }

        if useMemory {
            let memoryWords = Array(order.prefix(3))
            activities.append(.memory(makeMemory(lessonID: lesson.seedKey, words: memoryWords, rng: &rng)))
        }
        if let buildWord, useBuild, let solution = RomanTiles.solution(for: buildWord.kashmiriRoman) {
            activities.append(.build(makeBuild(
                lessonID: lesson.seedKey,
                word: buildWord,
                solution: solution,
                pool: distractorPool,
                rng: &rng
            )))
        }
        if useQuick {
            activities.append(.quick(makeQuick(
                lessonID: lesson.seedKey,
                order: order,
                pool: distractorPool,
                seconds: max(quickSeconds, 8),
                rng: &rng
            )))
        }
        if count >= 4, let review = reviewWords.shuffled(using: &rng).first {
            let exercise = makeExercise(
                lessonID: lesson.seedKey,
                index: 10_000,
                kind: mode == .picture ? .listenChooseVisual : .romanChooseEnglish,
                prompt: review,
                pool: distractorPool,
                rng: &rng
            )
            activities.append(.choice(exercise, review: true))
        }
        return activities
    }

    private func kind(for mode: LearnerMode, index: Int) -> ExerciseKind {
        switch mode {
        case .picture:
            return index.isMultiple(of: 2) ? .listenChooseVisual : .visualChooseRoman
        case .reader:
            switch index % 3 {
            case 0: return .listenChooseRoman
            case 1: return .romanChooseEnglish
            default: return .romanChooseVisual
            }
        }
    }

    private func makeExercise(
        lessonID: String,
        index: Int,
        kind: ExerciseKind,
        prompt: LexiconWord,
        pool: [LexiconWord],
        rng: inout SeededGenerator
    ) -> Exercise {
        var pool = pool
        if !pool.contains(where: { $0.id == prompt.id }) {
            pool.append(prompt)
        }
        let pictureKinds: Set<ExerciseKind> = [.listenChooseVisual, .visualChooseRoman, .romanChooseVisual]
        let target = pictureKinds.contains(kind) ? 3 : 4
        let choiceCount = max(1, min(target, pool.count))
        var others = pool.filter { $0.id != prompt.id }
        others.shuffle(using: &rng)
        var choices = [prompt] + Array(others.prefix(choiceCount - 1))
        choices.shuffle(using: &rng)
        return Exercise(
            id: "\(lessonID)#\(index)#\(kind.rawValue)#\(prompt.id)",
            kind: kind,
            prompt: prompt,
            choices: choices,
            correctWordId: prompt.id
        )
    }

    private func makeMemory(lessonID: String, words: [LexiconWord], rng: inout SeededGenerator) -> MemoryChallenge {
        var cards: [MemoryCard] = []
        for word in words {
            cards.append(MemoryCard(id: "\(word.id)#picture", word: word, showsPicture: true))
            cards.append(MemoryCard(id: "\(word.id)#word", word: word, showsPicture: false))
        }
        cards.shuffle(using: &rng)
        return MemoryChallenge(id: "\(lessonID)#memory", cards: cards)
    }

    private func makeBuild(
        lessonID: String,
        word: LexiconWord,
        solution: [String],
        pool: [LexiconWord],
        rng: inout SeededGenerator
    ) -> WordBuildChallenge {
        var extras: [String] = []
        for other in pool where other.id != word.id {
            guard let chunks = RomanTiles.solution(for: other.kashmiriRoman) else { continue }
            for chunk in chunks where !solution.contains(chunk) && !extras.contains(chunk) {
                extras.append(chunk)
                if extras.count == 2 { break }
            }
            if extras.count == 2 { break }
        }
        var tiles = (solution + extras).enumerated().map { offset, text in
            BuildTile(id: "\(lessonID)#tile#\(offset)#\(text)", text: text)
        }
        tiles.shuffle(using: &rng)
        return WordBuildChallenge(id: "\(lessonID)#build", word: word, solution: solution, tiles: tiles)
    }

    private func makeQuick(
        lessonID: String,
        order: [LexiconWord],
        pool: [LexiconWord],
        seconds: Int,
        rng: inout SeededGenerator
    ) -> QuickChallenge {
        var rounds: [Exercise] = []
        for index in 0..<3 {
            let prompt = order[index % order.count]
            rounds.append(makeExercise(
                lessonID: lessonID,
                index: 5_000 + index,
                kind: .listenChooseRoman,
                prompt: prompt,
                pool: pool,
                rng: &rng
            ))
        }
        return QuickChallenge(id: "\(lessonID)#quick", rounds: rounds, seconds: seconds)
    }
}

struct Achievement: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(id: "first-word", title: "First Word", detail: "Heard a Kashmiri word and got it."),
        Achievement(id: "first-lesson", title: "First Lesson", detail: "Finished a lesson on the path."),
        Achievement(id: "five-lessons", title: "Five Lessons", detail: "Completed five lessons."),
        Achievement(id: "perfect-lesson", title: "Perfect Lesson", detail: "Earned three stars on a lesson."),
        Achievement(id: "vocabulary-explorer", title: "Vocabulary Explorer", detail: "Practiced a wide set of words."),
        Achievement(id: "memory-master", title: "Memory Master", detail: "Matched a memory round with no misses."),
        Achievement(id: "kashmiri-champion", title: "Kashmiri Champion", detail: "Finished every lesson on the path.")
    ]

    static func find(_ id: String) -> Achievement? {
        all.first { $0.id == id }
    }
}

enum AchievementEvaluator {
    static func newlyEarned(profile: LearnerProfile, economy: EconomyConfig, totalLessons: Int) -> [String] {
        let owned = Set(profile.achievementIds)
        let learned = profile.wordStats.values.filter { $0.correct > 0 }.count
        let completed = profile.lessonStats.values.filter { $0.completedAt != nil }.count
        let perfect = profile.lessonStats.values.contains { $0.stars >= 3 }
        let checks: [(String, Bool)] = [
            ("first-word", learned >= 1),
            ("first-lesson", completed >= 1),
            ("five-lessons", completed >= max(economy.lessonMilestone, 1)),
            ("perfect-lesson", perfect),
            ("vocabulary-explorer", learned >= max(economy.explorerWordCount, 1)),
            ("memory-master", profile.memoryPerfects >= 1),
            ("kashmiri-champion", totalLessons > 0 && completed >= totalLessons)
        ]
        return checks.compactMap { id, passed in
            passed && !owned.contains(id) ? id : nil
        }
    }
}

enum ParentGate {
    static func puzzle(seed: UInt64) -> (left: Int, right: Int, answer: Int) {
        var rng = SeededGenerator(seed: seed == 0 ? 1 : seed)
        let left = Int(rng.next() % 8) + 4
        let right = Int(rng.next() % 8) + 3
        return (left, right, left + right)
    }
}
