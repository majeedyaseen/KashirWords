import Foundation

/// Why an event was refused (contract `ProgressEventResult.reason`).
enum ProgressRejection: String, Error, Codable, Sendable {
    case invalidEvent = "invalid_event"
    case invalidPayload = "invalid_payload"
    case unknownEventType = "unknown_event_type"
    case unsupportedPayloadVersion = "unsupported_payload_version"
    case unknownLesson = "unknown_lesson"
    case unknownContentVersion = "unknown_content_version"
    case eventIDConflict = "event_id_conflict"
    case alreadyImported = "already_imported"
    case alreadyRecorded = "already_recorded"
    case occurredInFuture = "occurred_in_future"
}

enum ProgressEventType: String, Codable, Sendable {
    case exerciseAnswered, lessonCompleted, reviewCompleted, achievementUnlocked, dailyGoalMet, legacyProgressImported
}

/// A calendar day without a time zone.
struct LocalDay: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    /// Days since 1970-01-01.
    let number: Int

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    init(number: Int) { self.number = number }

    init(utcDayOf date: Date) { number = Int((date.timeIntervalSince1970 / 86_400).rounded(.down)) }

    init?(_ string: String) {
        guard let match = string.wholeMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/), let year = Int(match.1), let month = Int(match.2), let day = Int(match.3), year >= 1900 else { return nil }
        let components = DateComponents(calendar: Self.calendar, timeZone: .gmt, year: year, month: month, day: day)
        guard components.isValidDate, let date = components.date else { return nil }
        self.init(utcDayOf: date)
    }

    var description: String {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(number) * 86_400))
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func < (lhs: LocalDay, rhs: LocalDay) -> Bool { lhs.number < rhs.number }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = LocalDay(try container.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a date") }
        self = day
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// The payloads of contracts/schemas/progress-<type>.v1.schema.json.
/// `ProgressEventTests` checks that this code and those schemas accept the same payloads.
enum ProgressPayload: Sendable {
    enum Mode: String, Codable, Sendable { case pictures, words }

    struct Exercise: Codable, Sendable {
        var lessonAttemptId: EntityID
        var exerciseType: String
        var mode: Mode
        var correct: Bool
        var attempt: Int
        var durationMs: Int?
    }

    struct Lesson: Codable, Sendable {
        var lessonAttemptId: EntityID
        var mode: Mode
        var questionCount: Int
        var correctCount: Int
        var durationMs: Int?
        var clientStars: Int?
        var clientXp: Int?
        var localDate: LocalDay?
    }

    struct Review: Codable, Sendable {
        var reviewSessionId: EntityID
        var mode: Mode
        var questionCount: Int
        var correctCount: Int
        var wordIds: [EntityID]
    }

    struct Achievement: Codable, Sendable { var achievementKey: String }

    struct DailyGoal: Codable, Sendable { var localDate: LocalDay; var goalXp: Int }

    struct LegacyImport: Codable, Sendable {
        enum Source: String, Codable, Sendable { case v2LearnerProfile }
        struct Lesson: Codable, Sendable {
            var lessonId: EntityID
            var stars: Int
            var bestAccuracy: Double
            var attempts: Int
            @ExplicitNull var completedAt: ProgressTime?
        }
        var source: Source
        var totalXp: Int
        var lessons: [Lesson]
        var achievementKeys: [String]?
    }

    case exercise(Exercise), lesson(Lesson), review(Review), achievement(Achievement), dailyGoal(DailyGoal), legacyImport(LegacyImport)

    var type: ProgressEventType {
        switch self {
        case .exercise: .exerciseAnswered
        case .lesson: .lessonCompleted
        case .review: .reviewCompleted
        case .achievement: .achievementUnlocked
        case .dailyGoal: .dailyGoalMet
        case .legacyImport: .legacyProgressImported
        }
    }

    /// Two accepted events of one installation never share this key. nil: no such rule.
    var onceKey: String? {
        switch self {
        case .exercise: nil
        case .lesson(let lesson): "\(type.rawValue):\(lesson.lessonAttemptId)"
        case .review(let review): "\(type.rawValue):\(review.reviewSessionId)"
        case .achievement(let achievement): Self.onceKey(achievement: achievement.achievementKey)
        case .dailyGoal(let goal): "\(type.rawValue):\(goal.localDate)"
        case .legacyImport: "\(type.rawValue):"
        }
    }

    static func onceKey(achievement key: String) -> String { "\(ProgressEventType.achievementUnlocked.rawValue):\(key)" }

    init(_ type: ProgressEventType, _ object: [String: JSONValue]) throws(ProgressRejection) {
        func decode<T: Codable>(_ type: T.Type, _ keys: Set<String>) throws(ProgressRejection) -> T {
            // Null is not the same as absent in the schemas, and unknown fields are refused so that
            // personal data cannot slip in.
            guard keys.isSuperset(of: object.keys), !object.values.contains(.null), let value = try? JSONValue.object(object).decoded(as: type) else { throw .invalidPayload }
            return value
        }
        func require(_ condition: Bool) throws(ProgressRejection) { if !condition { throw .invalidPayload } }
        func validKey(_ key: String) -> Bool { key.wholeMatch(of: /[a-zA-Z0-9._-]{1,64}/) != nil }

        switch type {
        case .exerciseAnswered:
            let value = try decode(Exercise.self, ["lessonAttemptId", "exerciseType", "mode", "correct", "attempt", "durationMs"])
            try require((1...64).contains(value.exerciseType.unicodeScalars.count) && !value.exerciseType.unicodeScalars.contains("\0"))
            try require(value.attempt >= 1 && (0...3_600_000).contains(value.durationMs ?? 0))
            self = .exercise(value)
        case .lessonCompleted:
            let value = try decode(Lesson.self, ["lessonAttemptId", "mode", "questionCount", "correctCount", "durationMs", "clientStars", "clientXp", "localDate"])
            try require((0...200).contains(value.questionCount) && (0...value.questionCount).contains(value.correctCount))
            try require((0...86_400_000).contains(value.durationMs ?? 0) && (0...3).contains(value.clientStars ?? 0) && value.clientXp ?? 0 >= 0)
            self = .lesson(value)
        case .reviewCompleted:
            let value = try decode(Review.self, ["reviewSessionId", "mode", "questionCount", "correctCount", "wordIds"])
            try require((1...200).contains(value.questionCount) && (0...value.questionCount).contains(value.correctCount))
            try require(value.wordIds.count <= 200 && Set(value.wordIds).count == value.wordIds.count)
            self = .review(value)
        case .achievementUnlocked:
            let value = try decode(Achievement.self, ["achievementKey"])
            try require(validKey(value.achievementKey))
            self = .achievement(value)
        case .dailyGoalMet:
            let value = try decode(DailyGoal.self, ["localDate", "goalXp"])
            try require(value.goalXp >= 1)
            self = .dailyGoal(value)
        case .legacyProgressImported:
            let value = try decode(LegacyImport.self, ["source", "totalXp", "lessons", "achievementKeys"])
            let lessonKeys: Set = ["lessonId", "stars", "bestAccuracy", "attempts", "completedAt"]
            if case .array(let lessons)? = object["lessons"] {
                try require(lessons.allSatisfy { lessonKeys.isSuperset(of: ($0.objectValue ?? [:]).keys) })
            }
            let keys = value.achievementKeys ?? []
            try require((0...1_000_000).contains(value.totalXp) && value.lessons.count <= 500 && keys.allSatisfy(validKey) && Set(keys).count == keys.count)
            try require(value.lessons.allSatisfy { (0...3).contains($0.stars) && (0...1).contains($0.bestAccuracy) && $0.attempts >= 0 })
            self = .legacyImport(value)
        }
    }

    /// The payload as stored: known fields only, IDs in lowercase.
    func json() throws -> JSONValue {
        switch self {
        case .exercise(let value): try .from(value)
        case .lesson(let value): try .from(value)
        case .review(let value): try .from(value)
        case .achievement(let value): try .from(value)
        case .dailyGoal(let value): try .from(value)
        case .legacyImport(let value): try .from(value)
        }
    }
}

/// An RFC 3339 time, with or without fractions of a second.
struct ProgressTime: Codable, Sendable {
    var date: Date

    private static let earliest = LocalDay("1900-01-02")!

    init?(_ string: String) {
        guard let date = (try? Date(string, strategy: .iso8601)) ?? (try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))),
              LocalDay(utcDayOf: date) >= Self.earliest
        else { return nil }
        self.date = date
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let time = ProgressTime(try container.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a time") }
        self = time
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(date)
    }
}

/// Contract `ProgressEvent`, checked as far as possible without the database.
struct ProgressEvent: Sendable {
    var id: EntityID
    var occurredAt: Date
    var contentVersion: Int
    var lessonID: EntityID?
    var wordID: EntityID?
    var payload: ProgressPayload

    init(id: EntityID, _ object: [String: JSONValue], now: Date) throws(ProgressRejection) {
        func string(_ key: String) -> String? { if case .string(let value)? = object[key] { value } else { nil } }
        func integer(_ key: String) -> Int? { if case .integer(let value)? = object[key] { value } else { nil } }
        func optionalID(_ key: String) throws(ProgressRejection) -> EntityID? {
            switch object[key] {
            case nil, .null: return nil
            case .string(let raw)?:
                guard let id = EntityID(raw) else { throw .invalidEvent }
                return id
            default: throw .invalidEvent
            }
        }

        guard let rawType = string("type"), let time = string("occurredAt").flatMap(ProgressTime.init), let payloadVersion = integer("payloadVersion"), payloadVersion >= 1,
              let contentVersion = integer("contentVersion"), contentVersion >= 0, let fields = object["payload"]?.objectValue
        else { throw .invalidEvent }
        self.id = id
        self.contentVersion = contentVersion
        occurredAt = time.date
        lessonID = try optionalID("lessonId")
        wordID = try optionalID("wordId")
        guard let type = ProgressEventType(rawValue: rawType) else { throw .unknownEventType }
        guard payloadVersion == 1 else { throw .unsupportedPayloadVersion }
        payload = try ProgressPayload(type, fields)

        let latest = now.addingTimeInterval(86_400)
        guard occurredAt <= latest else { throw .occurredInFuture }
        switch payload {
        case .lesson(let lesson):
            guard lessonID != nil else { throw .invalidEvent }
            if let day = lesson.localDate, abs(day.number - LocalDay(utcDayOf: occurredAt).number) > 1 { throw .invalidPayload }
        case .legacyImport(let legacy):
            guard legacy.lessons.allSatisfy({ ($0.completedAt?.date ?? now) <= latest }) else { throw .occurredInFuture }
        default: break
        }
    }

    /// The learner's day of a finished lesson.
    var activeDay: LocalDay? {
        guard case .lesson(let lesson) = payload else { return nil }
        return lesson.localDate ?? LocalDay(utcDayOf: occurredAt)
    }
}

extension JSONValue {
    func decoded<T: Decodable>(as type: T.Type) throws -> T {
        try CanonicalJSON.decoder.decode(type, from: CanonicalJSON.encoder.encode(self))
    }
}
