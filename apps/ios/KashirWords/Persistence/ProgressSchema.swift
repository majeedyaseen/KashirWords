import Foundation
import SwiftData

/// Local learner progress, stored with SwiftData (ADR-0008). Versioned so later milestones
/// (event queue, M6) add a `ProgressSchemaV2` with a migration stage instead of editing V1.
enum ProgressSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [LearnerRecord.self, WordProgressRecord.self, LessonProgressRecord.self]
    }

    /// One row per installation: learner settings and totals.
    @Model
    final class LearnerRecord {
        @Attribute(.unique) var key: String
        var mode: String?
        var xp: Int
        var nickname: String
        var avatarId: String
        var achievementIds: [String]
        var streakCount: Int
        var lastActiveDay: String?
        var dailyGoal: Int?
        var dailyXP: Int
        var dailyXPDay: String?
        var memoryPerfects: Int
        /// When the V2 JSON profile was imported, if it was.
        var importedLegacyProfileAt: Date?

        init(key: String = LearnerRecord.singletonKey) {
            self.key = key
            xp = 0
            nickname = ""
            avatarId = "sheen"
            achievementIds = []
            streakCount = 0
            dailyXP = 0
            memoryPerfects = 0
        }

        static let singletonKey = "learner"
    }

    @Model
    final class WordProgressRecord {
        @Attribute(.unique) var wordId: UUID
        var correct: Int
        var incorrect: Int
        var dueDate: Date?

        init(wordId: UUID, correct: Int, incorrect: Int, dueDate: Date?) {
            self.wordId = wordId
            self.correct = correct
            self.incorrect = incorrect
            self.dueDate = dueDate
        }
    }

    @Model
    final class LessonProgressRecord {
        @Attribute(.unique) var lessonId: UUID
        var stars: Int
        var bestAccuracy: Double
        var xpAwarded: Int
        var completedAt: Date?
        var attempts: Int

        init(lessonId: UUID, stars: Int, bestAccuracy: Double, xpAwarded: Int, completedAt: Date?, attempts: Int) {
            self.lessonId = lessonId
            self.stars = stars
            self.bestAccuracy = bestAccuracy
            self.xpAwarded = xpAwarded
            self.completedAt = completedAt
            self.attempts = attempts
        }
    }
}

typealias LearnerRecord = ProgressSchemaV1.LearnerRecord
typealias WordProgressRecord = ProgressSchemaV1.WordProgressRecord
typealias LessonProgressRecord = ProgressSchemaV1.LessonProgressRecord

enum ProgressMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [ProgressSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
