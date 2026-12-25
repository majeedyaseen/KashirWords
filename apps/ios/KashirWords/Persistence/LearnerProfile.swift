import Foundation

struct WordStat: Codable, Equatable, Sendable {
    var correct: Int
    var incorrect: Int
    var dueDate: Date?
}

struct LessonStat: Equatable, Sendable {
    var stars: Int
    var bestAccuracy: Double
    var xpAwarded: Int
    var completedAt: Date?
    var attempts: Int

    init(stars: Int, bestAccuracy: Double, xpAwarded: Int, completedAt: Date?, attempts: Int = 0) {
        self.stars = stars
        self.bestAccuracy = bestAccuracy
        self.xpAwarded = xpAwarded
        self.completedAt = completedAt
        self.attempts = attempts
    }
}

extension LessonStat: Codable {
    private enum CodingKeys: String, CodingKey {
        case stars
        case bestAccuracy
        case xpAwarded
        case completedAt
        case attempts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stars = try container.decode(Int.self, forKey: .stars)
        bestAccuracy = try container.decode(Double.self, forKey: .bestAccuracy)
        xpAwarded = try container.decode(Int.self, forKey: .xpAwarded)
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        attempts = try container.decodeIfPresent(Int.self, forKey: .attempts) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(stars, forKey: .stars)
        try container.encode(bestAccuracy, forKey: .bestAccuracy)
        try container.encode(xpAwarded, forKey: .xpAwarded)
        try container.encodeIfPresent(completedAt, forKey: .completedAt)
        try container.encode(attempts, forKey: .attempts)
    }
}

struct LearnerProfile: Equatable, Sendable {
    var mode: LearnerMode?
    var xp: Int
    /// Keyed by word ID (UUID). See `LearnerProfile.init(from:)` for legacy slug keys.
    var wordStats: [UUID: WordStat]
    /// Keyed by lesson ID (UUID).
    var lessonStats: [UUID: LessonStat]
    var nickname: String
    var achievementIds: [String]
    var streakCount: Int
    var lastActiveDay: String?
    var dailyGoal: Int?
    var dailyXP: Int
    var dailyXPDay: String?
    var memoryPerfects: Int
    var avatarId: String

    var totalStars: Int {
        lessonStats.values.reduce(0) { $0 + $1.stars }
    }

    var completedLessonIds: Set<UUID> {
        Set(lessonStats.filter { $0.value.completedAt != nil }.keys)
    }

    var lessonsCompleted: Int {
        lessonStats.values.filter { $0.completedAt != nil }.count
    }

    var wordsLearned: Int {
        wordStats.values.filter { $0.correct > 0 }.count
    }

    static let empty = LearnerProfile(
        mode: nil,
        xp: 0,
        wordStats: [:],
        lessonStats: [:],
        nickname: "",
        achievementIds: [],
        streakCount: 0,
        lastActiveDay: nil,
        dailyGoal: nil,
        dailyXP: 0,
        dailyXPDay: nil,
        memoryPerfects: 0,
        avatarId: "sheen"
    )
}

extension LearnerProfile: Codable {
    private enum CodingKeys: String, CodingKey {
        case mode
        case xp
        case wordStats
        case lessonStats
        case nickname
        case achievementIds
        case streakCount
        case lastActiveDay
        case dailyGoal
        case dailyXP
        case dailyXPDay
        case memoryPerfects
        case avatarId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = try container.decodeIfPresent(LearnerMode.self, forKey: .mode)
        xp = try container.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        wordStats = Self.identified(try container.decodeIfPresent([String: WordStat].self, forKey: .wordStats), kind: .word)
        lessonStats = Self.identified(try container.decodeIfPresent([String: LessonStat].self, forKey: .lessonStats), kind: .lesson)
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        achievementIds = try container.decodeIfPresent([String].self, forKey: .achievementIds) ?? []
        streakCount = try container.decodeIfPresent(Int.self, forKey: .streakCount) ?? 0
        lastActiveDay = try container.decodeIfPresent(String.self, forKey: .lastActiveDay)
        dailyGoal = try container.decodeIfPresent(Int.self, forKey: .dailyGoal)
        dailyXP = try container.decodeIfPresent(Int.self, forKey: .dailyXP) ?? 0
        dailyXPDay = try container.decodeIfPresent(String.self, forKey: .dailyXPDay)
        memoryPerfects = try container.decodeIfPresent(Int.self, forKey: .memoryPerfects) ?? 0
        avatarId = try container.decodeIfPresent(String.self, forKey: .avatarId) ?? "sheen"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(mode, forKey: .mode)
        try container.encode(xp, forKey: .xp)
        try container.encode(Self.keyed(wordStats), forKey: .wordStats)
        try container.encode(Self.keyed(lessonStats), forKey: .lessonStats)
        try container.encode(nickname, forKey: .nickname)
        try container.encode(achievementIds, forKey: .achievementIds)
        try container.encode(streakCount, forKey: .streakCount)
        try container.encodeIfPresent(lastActiveDay, forKey: .lastActiveDay)
        try container.encodeIfPresent(dailyGoal, forKey: .dailyGoal)
        try container.encode(dailyXP, forKey: .dailyXP)
        try container.encodeIfPresent(dailyXPDay, forKey: .dailyXPDay)
        try container.encode(memoryPerfects, forKey: .memoryPerfects)
        try container.encode(avatarId, forKey: .avatarId)
    }

    /// Profiles saved before M1 key stats by legacy slug (`vegetables.brinjal`, `vegetables-1`).
    /// They are converted to the deterministic seed IDs of ADR-0003, so no progress is lost.
    /// When a UUID key and its legacy slug both exist, the UUID entry wins.
    static func identified<Value>(_ stats: [String: Value]?, kind: SeedIdentity.Kind) -> [UUID: Value] {
        var result: [UUID: Value] = [:]
        let entries = stats ?? [:]
        for (key, value) in entries where UUID(uuidString: key) == nil {
            result[SeedIdentity.id(kind, key)] = value
        }
        for (key, value) in entries {
            if let id = UUID(uuidString: key) {
                result[id] = value
            }
        }
        return result
    }

    static func keyed<Value>(_ stats: [UUID: Value]) -> [String: Value] {
        Dictionary(uniqueKeysWithValues: stats.map { ($0.key.uuidString.lowercased(), $0.value) })
    }
}

struct LessonAnswer: Equatable, Sendable {
    var wordId: UUID
    var correct: Bool
    var isReview: Bool
    /// The kind of question, for the progress event; `nil` when the contract has no type for it.
    var exercise: Contract.ExerciseType?

    init(wordId: UUID, correct: Bool, isReview: Bool = false, exercise: Contract.ExerciseType? = nil) {
        self.wordId = wordId
        self.correct = correct
        self.isReview = isReview
        self.exercise = exercise
    }
}

/// A day as `YYYY-MM-DD` in the learner's time zone. Always Gregorian, as in the contract, whatever
/// calendar the device shows.
enum DayStamp {
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    static func key(_ date: Date, calendar: Calendar) -> String {
        let parts = gregorian(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        return gregorian(calendar).date(from: components)
    }
}
