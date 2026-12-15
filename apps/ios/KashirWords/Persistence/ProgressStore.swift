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

    init(wordId: UUID, correct: Bool, isReview: Bool = false) {
        self.wordId = wordId
        self.correct = correct
        self.isReview = isReview
    }
}

struct LessonOutcome: Equatable, Sendable {
    var correctCount: Int
    var totalCount: Int
    var accuracy: Double
    var stars: Int
    var xpEarned: Int
    var newAchievements: [String]
    var replayed: Bool
    var streak: Int
}

final class ProgressStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private(set) var profile: LearnerProfile

    init(directory: URL, filename: String = "learner-profile.json") throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent(filename)
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let data = try Data(contentsOf: fileURL)
                profile = try decoder.decode(LearnerProfile.self, from: data)
            } catch {
                let backup = fileURL.appendingPathExtension("bad")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: fileURL, to: backup)
                profile = .empty
                try save()
            }
        } else {
            profile = .empty
        }
    }

    static func applicationSupportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base.appendingPathComponent("KashirWords", isDirectory: true)
    }

    func setMode(_ mode: LearnerMode) throws {
        profile.mode = mode
        try save()
    }

    func setNickname(_ name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.nickname = String(trimmed.prefix(18))
        try save()
    }

    func setAvatar(_ avatarId: String) throws {
        profile.avatarId = avatarId
        try save()
    }

    func setDailyGoal(_ goal: Int?) throws {
        profile.dailyGoal = goal
        try save()
    }

    @discardableResult
    func recordSession(
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        features: FeatureFlags = FeatureFlags(),
        memoryPerfect: Bool = false,
        totalLessons: Int = 12,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> LessonOutcome {
        let total = answers.count
        let correct = answers.filter(\.correct).count
        let accuracy = total == 0 ? 0 : Double(correct) / Double(total)
        let stars = economy.stars(forAccuracy: accuracy)
        let already = profile.lessonStats[lessonId]?.completedAt != nil
        let scale = already ? min(max(economy.replayXpScale, 0), 1) : 1
        let base = correct * max(economy.xpPerCorrect, 0)
        var xpEarned = Int((Double(base) * scale).rounded(.toNearestOrAwayFromZero))
        if !already && accuracy + 0.000_001 >= 1 {
            xpEarned += max(economy.perfectLessonBonus, 0)
        }
        let reviewHits = answers.filter { $0.correct && $0.isReview }.count
        if !already {
            xpEarned += reviewHits * max(economy.reviewBonus, 0)
        }
        xpEarned = max(0, xpEarned)

        profile.xp += xpEarned
        for answer in answers {
            var stat = profile.wordStats[answer.wordId] ?? WordStat(correct: 0, incorrect: 0, dueDate: nil)
            if answer.correct {
                stat.correct += 1
                stat.dueDate = now.addingTimeInterval(86_400)
            } else {
                stat.incorrect += 1
                stat.dueDate = now
            }
            profile.wordStats[answer.wordId] = stat
        }

        var lesson = profile.lessonStats[lessonId] ?? LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil)
        lesson.stars = max(lesson.stars, stars)
        lesson.bestAccuracy = max(lesson.bestAccuracy, accuracy)
        lesson.xpAwarded += xpEarned
        lesson.completedAt = now
        lesson.attempts += 1
        profile.lessonStats[lessonId] = lesson

        if memoryPerfect {
            profile.memoryPerfects += 1
        }
        if features.streaks {
            registerStreak(on: now, calendar: calendar)
        }
        if features.dailyGoal {
            registerDailyXP(xpEarned, on: now, calendar: calendar)
        }

        var unlocked: [String] = []
        if features.badges {
            unlocked = AchievementEvaluator.newlyEarned(
                profile: profile,
                economy: economy,
                totalLessons: totalLessons
            )
            profile.achievementIds.append(contentsOf: unlocked)
        }
        try save()

        return LessonOutcome(
            correctCount: correct,
            totalCount: total,
            accuracy: accuracy,
            stars: stars,
            xpEarned: xpEarned,
            newAchievements: unlocked,
            replayed: already,
            streak: profile.streakCount
        )
    }

    private func registerStreak(on now: Date, calendar: Calendar) {
        let today = DayStamp.key(now, calendar: calendar)
        if profile.lastActiveDay == today {
            if profile.streakCount < 1 {
                profile.streakCount = 1
            }
            return
        }
        if let last = profile.lastActiveDay,
           let lastDate = DayStamp.date(last, calendar: calendar),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)),
           calendar.isDate(lastDate, inSameDayAs: yesterday) {
            profile.streakCount = max(profile.streakCount, 1) + 1
        } else {
            profile.streakCount = 1
        }
        profile.lastActiveDay = today
    }

    private func registerDailyXP(_ xp: Int, on now: Date, calendar: Calendar) {
        let today = DayStamp.key(now, calendar: calendar)
        if profile.dailyXPDay != today {
            profile.dailyXP = 0
            profile.dailyXPDay = today
        }
        profile.dailyXP += xp
    }

    private func save() throws {
        let data = try encoder.encode(profile)
        try data.write(to: fileURL, options: .atomic)
    }
}

enum DayStamp {
    static func key(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        return calendar.date(from: components)
    }
}
