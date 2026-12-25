import Foundation

/// A side of a word that an exercise can show or ask for.
enum WordFace: Hashable, Sendable {
    case picture
    case audio
    /// A written Kashmiri form; `nil` means the word's preferred learner-visible script.
    case written(Contract.Script?)
    case translation
}

extension LexiconWord {
    /// Scripts in the order lessons prefer them. A script without a learner-visible form is never shown.
    static let scriptPreference: [Contract.Script] = [.latin, .arabic, .devanagari]

    var preferredForm: String? { Self.scriptPreference.lazy.compactMap(writtenForm).first }

    func text(for face: WordFace) -> String? {
        switch face {
        case .written(let script): return script.map(writtenForm) ?? preferredForm
        case .translation: return english.isEmpty ? nil : english
        case .picture, .audio: return nil
        }
    }
}

/// One prompt with answers to pick from.
struct ChoiceQuestion: Identifiable, Equatable {
    var id: String
    var type: Contract.ExerciseType
    var word: LexiconWord
    var prompt: WordFace
    var answer: WordFace
    var choices: [LexiconWord]
    var isReview = false
    /// Replays allowed after the first automatic play; `nil` is unlimited.
    var maxReplays: Int?

    func isCorrect(_ choice: UUID) -> Bool { choice == word.id }
}

/// Tokens to bring to their targets: recordings (audio matching) or words (drag and drop).
struct MatchingBoard: Identifiable, Equatable {
    var id: String
    var type: Contract.ExerciseType
    var tokenFace: WordFace
    var targetFace: WordFace
    var tokens: [LexiconWord]
    var targets: [LexiconWord]
}

struct MemoryCard: Identifiable, Equatable, Hashable {
    var id: String
    var word: LexiconWord
    var face: WordFace
    var wordId: UUID { word.id }
}

struct MemoryChallenge: Identifiable, Equatable {
    var id: String
    var cards: [MemoryCard]
    var pairCount: Int { cards.count / 2 }
}

struct BuildTile: Identifiable, Equatable, Hashable {
    var id: String
    var text: String
}

struct WordBuildChallenge: Identifiable, Equatable {
    var id: String
    var word: LexiconWord
    var solution: [String]
    var tiles: [BuildTile]
}

struct QuickChallenge: Identifiable, Equatable {
    var id: String
    var rounds: [ChoiceQuestion]
    /// Per question; `nil` is untimed.
    var seconds: Int?
}

/// Meeting a word: see it, hear it, say it. Never scored.
struct WordDiscovery: Identifiable, Equatable {
    var id: String
    var word: LexiconWord
}

enum PlayActivity: Identifiable, Equatable {
    case discover(WordDiscovery)
    case choice(ChoiceQuestion)
    case match(MatchingBoard)
    case memory(MemoryChallenge)
    /// Word building from the V2 app. The contract has no type for it, so only lessons without a
    /// configured sequence include it.
    case build(WordBuildChallenge)
    case quick(QuickChallenge)

    var id: String {
        switch self {
        case .discover(let item): return item.id
        case .choice(let item): return item.id
        case .match(let item): return item.id
        case .memory(let item): return item.id
        case .build(let item): return item.id
        case .quick(let item): return item.id
        }
    }

    /// The contract type; `nil` for word building.
    var type: Contract.ExerciseType? {
        switch self {
        case .discover: return .wordDiscovery
        case .choice(let question): return question.type
        case .match(let board): return board.type
        case .memory: return .memoryMatching
        case .build: return nil
        case .quick: return .quickChallenge
        }
    }

    var words: [LexiconWord] {
        switch self {
        case .discover(let item): return [item.word]
        case .choice(let question): return [question.word] + question.choices
        case .match(let board): return board.tokens + board.targets
        case .memory(let challenge): return challenge.cards.map(\.word)
        case .build(let challenge): return [challenge.word]
        case .quick(let challenge): return challenge.rounds.flatMap { [$0.word] + $0.choices }
        }
    }
}

struct LessonPlan: Equatable {
    var activities: [PlayActivity] = []
    /// Configured exercises this content or mode could not support (reported, never shown broken).
    var skipped: [ContentIssue] = []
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
            let end = index + min(2, remain)
            parts.append(String(chars[index..<end]))
            index = end
        }
        return parts.count >= 2 ? parts : nil
    }
}

/// Typed reading of `ExerciseStep.config` (`contracts/schemas/exercise-<type>.schema.json`).
/// Unknown keys and values of the wrong type are ignored.
extension Contract.ExerciseStep {
    func applies(to mode: LearnerMode) -> Bool {
        guard let modes, !modes.isEmpty else { return true }
        return modes.contains(mode == .picture ? "pictures" : "words")
    }

    /// 2–6 answers: what the editor set, else by difficulty.
    var choiceCount: Int {
        let byDifficulty = ["beginner": 3, "intermediate": 4, "advanced": 5][difficulty] ?? 3
        return min(max(answerChoiceCount ?? byDifficulty, 2), 6)
    }

    func configValue(_ key: String) -> JSONValue? {
        if case .object(let values)? = config { return values[key] }
        return nil
    }

    func configInt(_ key: String) -> Int? {
        if case .number(let value)? = configValue(key), value.isFinite, abs(value) < 1_000_000 { return Int(value) }
        return nil
    }

    func configString(_ key: String) -> String? {
        if case .string(let value)? = configValue(key) { return value }
        return nil
    }

    func configUUIDs(_ key: String) -> Set<UUID>? {
        guard case .array(let values)? = configValue(key) else { return nil }
        return Set(values.compactMap { if case .string(let raw) = $0 { return UUID(uuidString: raw) } else { return nil } })
    }
}
