import Foundation

enum LearnerMode: String, Codable, CaseIterable, Identifiable {
    case picture
    case reader

    var id: String { rawValue }

    var title: String {
        switch self {
        case .picture: return "Pictures"
        case .reader: return "Words"
        }
    }

    var detail: String {
        switch self {
        case .picture: return "Hear the word and tap the picture."
        case .reader: return "Match English and Kashmiri words."
        }
    }
}

enum VisualKind: String, Codable, Hashable {
    case emoji
    case color
    case numeral
    case symbol
}

struct WordVisual: Codable, Equatable, Hashable {
    var kind: VisualKind
    var value: String
}

struct LexiconWord: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var category: String
    var english: String
    var kashmiriRoman: String
    var kashmiriScript: String?
    var audio: String
    var visual: WordVisual
}

struct CurriculumLesson: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var title: String
    var wordIds: [String]
    var exerciseCount: Int
}

struct CurriculumUnit: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var title: String
    var entitlement: String
    var symbolName: String
    var lessons: [CurriculumLesson]
}

struct CurriculumCourse: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var title: String
    var units: [CurriculumUnit]
}

struct FeatureFlags: Codable, Equatable {
    var learnerModePicker: Bool
    var streaks: Bool
    var badges: Bool
    var dailyGoal: Bool
    var parentalGate: Bool
    var subscriptions: Bool
    var hearts: Bool

    init(
        learnerModePicker: Bool = true,
        streaks: Bool = false,
        badges: Bool = false,
        dailyGoal: Bool = false,
        parentalGate: Bool = false,
        subscriptions: Bool = false,
        hearts: Bool = false
    ) {
        self.learnerModePicker = learnerModePicker
        self.streaks = streaks
        self.badges = badges
        self.dailyGoal = dailyGoal
        self.parentalGate = parentalGate
        self.subscriptions = subscriptions
        self.hearts = hearts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        learnerModePicker = try container.decodeIfPresent(Bool.self, forKey: .learnerModePicker) ?? true
        streaks = try container.decodeIfPresent(Bool.self, forKey: .streaks) ?? false
        badges = try container.decodeIfPresent(Bool.self, forKey: .badges) ?? false
        dailyGoal = try container.decodeIfPresent(Bool.self, forKey: .dailyGoal) ?? false
        parentalGate = try container.decodeIfPresent(Bool.self, forKey: .parentalGate) ?? false
        subscriptions = try container.decodeIfPresent(Bool.self, forKey: .subscriptions) ?? false
        hearts = try container.decodeIfPresent(Bool.self, forKey: .hearts) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(learnerModePicker, forKey: .learnerModePicker)
        try container.encode(streaks, forKey: .streaks)
        try container.encode(badges, forKey: .badges)
        try container.encode(dailyGoal, forKey: .dailyGoal)
        try container.encode(parentalGate, forKey: .parentalGate)
        try container.encode(subscriptions, forKey: .subscriptions)
        try container.encode(hearts, forKey: .hearts)
    }

    private enum CodingKeys: String, CodingKey {
        case learnerModePicker
        case streaks
        case badges
        case dailyGoal
        case parentalGate
        case subscriptions
        case hearts
    }
}

struct StarThreshold: Codable, Equatable, Hashable {
    var minimumAccuracy: Double
    var stars: Int
}

struct EconomyConfig: Codable, Equatable {
    var xpPerCorrect: Int
    var starThresholds: [StarThreshold]
    var dailyGoalOptions: [Int]

    func stars(forAccuracy accuracy: Double) -> Int {
        let clamped = min(max(accuracy, 0), 1)
        let ranked = starThresholds.sorted { lhs, rhs in
            if lhs.minimumAccuracy == rhs.minimumAccuracy {
                return lhs.stars < rhs.stars
            }
            return lhs.minimumAccuracy < rhs.minimumAccuracy
        }
        var awarded = 0
        for threshold in ranked where clamped + 0.000_001 >= threshold.minimumAccuracy {
            awarded = max(awarded, threshold.stars)
        }
        return awarded
    }
}

struct EntitlementProduct: Codable, Equatable, Hashable, Identifiable {
    var id: String
    var entitlement: String
    var displayName: String
}

struct EntitlementsConfig: Codable, Equatable {
    var products: [EntitlementProduct]
}

struct LearningContent: Equatable {
    var words: [LexiconWord]
    var wordsById: [String: LexiconWord]
    var courses: [CurriculumCourse]
    var features: FeatureFlags
    var economy: EconomyConfig
    var entitlements: EntitlementsConfig

    func words(in unit: CurriculumUnit) -> [LexiconWord] {
        var seen = Set<String>()
        var result: [LexiconWord] = []
        for id in unit.lessons.flatMap(\.wordIds) {
            guard seen.insert(id).inserted, let word = wordsById[id] else { continue }
            result.append(word)
        }
        return result
    }
}

struct LexiconFile: Codable {
    var words: [LexiconWord]
}

struct CurriculumFile: Codable {
    var courses: [CurriculumCourse]
}

enum ContentError: Error, Equatable, LocalizedError {
    case missingFile(String)
    case invalidJSON(String, String)
    case duplicateWord(String)
    case unknownWord(String)
    case invalidWord(String)
    case duplicateLesson(String)
    case invalidLesson(String)
    case invalidEntitlement(String)
    case emptyCurriculum

    var errorDescription: String? {
        switch self {
        case .missingFile(let name):
            return "The lesson file \(name) is missing."
        case .invalidJSON(let name, let detail):
            return "The lesson file \(name) could not be read. \(detail)"
        case .duplicateWord(let id):
            return "The word \(id) is listed more than once."
        case .unknownWord(let id):
            return "A lesson points at an unknown word, \(id)."
        case .invalidWord(let id):
            return "The word \(id) is incomplete."
        case .duplicateLesson(let id):
            return "The lesson \(id) is listed more than once."
        case .invalidLesson(let id):
            return "The lesson \(id) has no words to practice."
        case .invalidEntitlement(let id):
            return "The unit \(id) has an unknown access level."
        case .emptyCurriculum:
            return "There are no lessons to play."
        }
    }
}
