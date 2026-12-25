import Foundation

/// Installations and progress sync (`contracts/openapi.yaml` 1.0.0-rc.3, docs/API_CONTRACT.md §9).
/// Wire format only, like the rest of `Contract`.
extension Contract {
    struct InstallationRegistration: Codable, Hashable, Sendable {
        var installationId: String
        var platform = "ios"
        var appVersion: String
    }

    struct RefreshRequest: Codable, Hashable, Sendable {
        var refreshToken: String
    }

    struct TokenPair: Codable, Hashable, Sendable {
        var accessToken: String
        var accessTokenExpiresAt: Date
        var refreshToken: String
        var refreshTokenExpiresAt: Date
    }

    struct ProgressEventResult: Codable, Hashable, Sendable {
        /// Open: any status is a final answer for its event.
        struct Status: RawRepresentable, Codable, Hashable, Sendable {
            var rawValue: String
            init(rawValue: String) { self.rawValue = rawValue }
            static let accepted = Self(rawValue: "accepted")
            static let duplicate = Self(rawValue: "duplicate")
            static let rejected = Self(rawValue: "rejected")
        }

        var eventId: UUID
        var status: Status
        var reason: String?
        var xpAwarded: Int?
    }

    struct ProgressSnapshot: Codable, Hashable, Sendable {
        struct Lesson: Codable, Hashable, Sendable {
            var lessonId: UUID
            var bestStars: Int
            var bestAccuracy: Double
            var completedCount: Int
            var lastCompletedAt: Date?
        }

        var totalXp: Int
        var currentStreakDays: Int
        var lastActiveDate: String?
        var lessons: [Lesson]
        var achievementKeys: [String]
        var lastEventReceivedAt: Date?
    }

    struct ProgressSyncResponse: Codable, Hashable, Sendable {
        var results: [ProgressEventResult]
        var snapshot: ProgressSnapshot
    }

    // MARK: Events

    struct ProgressEvent<Payload: Encodable>: Encodable {
        var eventId: String
        var type: String
        var occurredAt: Date
        var payloadVersion = 1
        var contentVersion: Int
        var lessonId: String?
        var wordId: String?
        var payload: Payload
    }

    /// `mode` of an event payload.
    enum ProgressMode: String, Codable, Sendable { case pictures, words }

    struct ExerciseAnsweredPayload: Encodable {
        var lessonAttemptId: String
        var exerciseType: String
        var mode: ProgressMode
        var correct: Bool
        var attempt: Int
    }

    struct LessonCompletedPayload: Encodable {
        var lessonAttemptId: String
        var mode: ProgressMode
        var questionCount: Int
        var correctCount: Int
        var clientStars: Int
        var clientXp: Int
        var localDate: String
    }

    struct ReviewCompletedPayload: Encodable {
        var reviewSessionId: String
        var mode: ProgressMode
        var questionCount: Int
        var correctCount: Int
        var wordIds: [String]
    }

    struct AchievementUnlockedPayload: Encodable { var achievementKey: String }

    struct DailyGoalMetPayload: Encodable { var localDate: String; var goalXp: Int }

    struct LegacyProgressPayload: Encodable {
        struct Lesson: Encodable {
            var lessonId: String
            var stars: Int
            var bestAccuracy: Double
            var attempts: Int
            var completedAt: Date?
        }
        var source = "v2LearnerProfile"
        var totalXp: Int
        var lessons: [Lesson]
        var achievementKeys: [String]
    }

    // MARK: Dates

    /// RFC 3339 times, with or without fractions of a second.
    static func progressDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = (try? Date(raw, strategy: .iso8601)) ?? (try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a time")
        }
        return decoder
    }

    static func progressEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return encoder
    }
}
