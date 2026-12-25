import Foundation
import SwiftData

/// Learner progress as the app sees it: a `LearnerProfile` snapshot plus the operations that
/// change it. Implementations persist every change before returning.
@MainActor
protocol ProgressRepository: AnyObject {
    var profile: LearnerProfile { get }
    func setMode(_ mode: LearnerMode) throws
    func setNickname(_ name: String) throws
    func setAvatar(_ avatarId: String) throws
    func setDailyGoal(_ goal: Int?) throws
    /// Marks a lesson as started (shown as "in progress" on the map until it is completed).
    func markLessonStarted(_ lessonId: UUID) throws
    /// Settles one finished play-through. `attemptId` identifies it: recording the same attempt
    /// again returns the first outcome and awards nothing.
    @discardableResult
    func recordSession(
        attemptId: UUID,
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        features: FeatureFlags,
        memoryPerfect: Bool,
        totalLessons: Int,
        contentVersion: Int,
        now: Date,
        calendar: Calendar
    ) throws -> LessonOutcome
}

extension ProgressRepository {
    @discardableResult
    func recordSession(
        attemptId: UUID = UUID(),
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        features: FeatureFlags = FeatureFlags(),
        memoryPerfect: Bool = false,
        totalLessons: Int = 12,
        contentVersion: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> LessonOutcome {
        try recordSession(attemptId: attemptId, lessonId: lessonId, answers: answers, economy: economy, features: features,
                          memoryPerfect: memoryPerfect, totalLessons: totalLessons, contentVersion: contentVersion, now: now, calendar: calendar)
    }
}

/// SwiftData-backed progress (ADR-0010). On first open it imports the V2 JSON profile, if any.
/// Every finished lesson also queues its progress events, in the same save (ADR-0021).
@MainActor
final class SwiftDataProgressRepository: ProgressRepository {
    let context: ModelContext
    private(set) var profile: LearnerProfile
    /// What happened to the V2 profile file when this store was opened (for diagnostics/tests).
    private(set) var legacyImport: LegacyImport
    /// Attempts already rewarded. An attempt lives only while its lesson is on screen, so this does
    /// not need to outlast the app; the queued events carry the attempt ID for the server.
    private var settledAttempts: [UUID: LessonOutcome] = [:]
    /// Lessons that can be reported in a baseline event; `nil` for all.
    let knownLessons: Set<UUID>?

    enum LegacyImport: Equatable {
        case notNeeded
        case imported
        case skippedUnreadable(String)
    }

    /// - Parameters:
    ///   - storeURL: SQLite location; `nil` keeps the store in memory (tests, previews).
    ///   - legacyProfile: the V2 JSON profile to import when the store is new.
    ///   - knownLessons: the bundled lessons, which every server knows.
    init(storeURL: URL?, legacyProfile: LegacyProfileFile?, knownLessons: Set<UUID>? = nil) throws {
        self.knownLessons = knownLessons
        let schema = Schema(versionedSchema: ProgressSchemaV2.self)
        let configuration = storeURL.map { ModelConfiguration(schema: schema, url: $0) }
            ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: ProgressMigrationPlan.self,
            configurations: [configuration]
        )
        context = ModelContext(container)
        context.autosaveEnabled = false
        profile = .empty
        legacyImport = .notNeeded

        if let existing = try Self.fetchLearner(context) {
            profile = try Self.snapshot(learner: existing, context: context)
        } else {
            var imported: Date?
            switch legacyProfile?.read() ?? .missing {
            case .missing:
                break
            case .unreadable(let reason):
                legacyImport = .skippedUnreadable(reason)
            case .profile(let legacy):
                profile = legacy
                imported = Date()
                legacyImport = .imported
            }
            try persist(profile, importedLegacyProfileAt: imported)
        }
        if try syncState() == nil { try startQueue() }
    }

    /// Default on-device location: `Application Support/KashirWords/Progress.store`.
    static func live(knownLessons: Set<UUID>? = nil) throws -> SwiftDataProgressRepository {
        let directory = try LegacyProfileFile.applicationSupportDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try SwiftDataProgressRepository(
            storeURL: directory.appendingPathComponent("Progress.store"),
            legacyProfile: LegacyProfileFile(directory: directory),
            knownLessons: knownLessons
        )
    }

    func setMode(_ mode: LearnerMode) throws {
        try update { $0.mode = mode }
    }

    func setNickname(_ name: String) throws {
        try update { $0.nickname = ProgressRules.nickname(name) }
    }

    func setAvatar(_ avatarId: String) throws {
        try update { $0.avatarId = avatarId }
    }

    func setDailyGoal(_ goal: Int?) throws {
        try update { $0.dailyGoal = goal }
    }

    func markLessonStarted(_ lessonId: UUID) throws {
        guard profile.lessonStats[lessonId] == nil else { return }
        try update { ProgressRules.markStarted(profile: &$0, lessonId: lessonId) }
    }

    @discardableResult
    func recordSession(
        attemptId: UUID,
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        features: FeatureFlags,
        memoryPerfect: Bool,
        totalLessons: Int,
        contentVersion: Int,
        now: Date,
        calendar: Calendar
    ) throws -> LessonOutcome {
        if let settled = settledAttempts[attemptId] { return settled }
        var next = profile
        let outcome = RewardEngine.settle(
            profile: &next, lessonId: lessonId, answers: answers, economy: economy, features: features,
            memoryPerfect: memoryPerfect, totalLessons: totalLessons, now: now, calendar: calendar
        )
        let events = try ProgressEventFactory(occurredAt: now, contentVersion: contentVersion, mode: next.mode, calendar: calendar)
            .lesson(attemptId: attemptId, lessonId: lessonId, answers: answers, outcome: outcome)
        try persist(next) { try self.enqueue(events) }
        profile = next
        settledAttempts[attemptId] = outcome
        return outcome
    }

    /// Applies a change to a copy, persists it, and only then publishes it, so a failed save
    /// never leaves the in-memory profile ahead of the store.
    private func update(_ change: (inout LearnerProfile) -> Void) throws {
        var next = profile
        change(&next)
        try persist(next)
        profile = next
    }

    /// Publishes a profile that has just been saved.
    func publish(_ saved: LearnerProfile) { profile = saved }

    /// - Parameter change: further changes that belong to the same save.
    func persist(_ profile: LearnerProfile, importedLegacyProfileAt: Date? = nil, with change: () throws -> Void = {}) throws {
        do {
            try change()
            let learner = try Self.fetchLearner(context) ?? {
                let record = LearnerRecord()
                context.insert(record)
                return record
            }()
            learner.mode = profile.mode?.rawValue
            learner.xp = profile.xp
            learner.nickname = profile.nickname
            learner.avatarId = profile.avatarId
            learner.achievementIds = profile.achievementIds
            learner.streakCount = profile.streakCount
            learner.lastActiveDay = profile.lastActiveDay
            learner.dailyGoal = profile.dailyGoal
            learner.dailyXP = profile.dailyXP
            learner.dailyXPDay = profile.dailyXPDay
            learner.memoryPerfects = profile.memoryPerfects
            if let importedLegacyProfileAt {
                learner.importedLegacyProfileAt = importedLegacyProfileAt
            }

            var words = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<WordProgressRecord>()).map { ($0.wordId, $0) })
            for (id, stat) in profile.wordStats {
                if let record = words.removeValue(forKey: id) {
                    record.correct = stat.correct
                    record.incorrect = stat.incorrect
                    record.dueDate = stat.dueDate
                } else {
                    context.insert(WordProgressRecord(wordId: id, correct: stat.correct, incorrect: stat.incorrect, dueDate: stat.dueDate))
                }
            }
            words.values.forEach(context.delete)

            var lessons = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<LessonProgressRecord>()).map { ($0.lessonId, $0) })
            for (id, stat) in profile.lessonStats {
                if let record = lessons.removeValue(forKey: id) {
                    record.stars = stat.stars
                    record.bestAccuracy = stat.bestAccuracy
                    record.xpAwarded = stat.xpAwarded
                    record.completedAt = stat.completedAt
                    record.attempts = stat.attempts
                } else {
                    context.insert(LessonProgressRecord(lessonId: id, stars: stat.stars, bestAccuracy: stat.bestAccuracy,
                                                        xpAwarded: stat.xpAwarded, completedAt: stat.completedAt, attempts: stat.attempts))
                }
            }
            lessons.values.forEach(context.delete)

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func fetchLearner(_ context: ModelContext) throws -> LearnerRecord? {
        var descriptor = FetchDescriptor<LearnerRecord>()
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private static func snapshot(learner: LearnerRecord, context: ModelContext) throws -> LearnerProfile {
        var profile = LearnerProfile.empty
        profile.mode = learner.mode.flatMap(LearnerMode.init(rawValue:))
        profile.xp = learner.xp
        profile.nickname = learner.nickname
        profile.avatarId = learner.avatarId
        profile.achievementIds = learner.achievementIds
        profile.streakCount = learner.streakCount
        profile.lastActiveDay = learner.lastActiveDay
        profile.dailyGoal = learner.dailyGoal
        profile.dailyXP = learner.dailyXP
        profile.dailyXPDay = learner.dailyXPDay
        profile.memoryPerfects = learner.memoryPerfects
        for record in try context.fetch(FetchDescriptor<WordProgressRecord>()) {
            profile.wordStats[record.wordId] = WordStat(correct: record.correct, incorrect: record.incorrect, dueDate: record.dueDate)
        }
        for record in try context.fetch(FetchDescriptor<LessonProgressRecord>()) {
            profile.lessonStats[record.lessonId] = LessonStat(
                stars: record.stars, bestAccuracy: record.bestAccuracy, xpAwarded: record.xpAwarded,
                completedAt: record.completedAt, attempts: record.attempts
            )
        }
        return profile
    }
}
