import Foundation

/// Everything that decides XP, stars and streaks: docs/API_CONTRACT.md §9, and the same results as
/// `RewardEngine` in the iOS app. Pure, so it can be tested without a database.
enum ProgressRules {
    static func accuracy(correct: Int, of total: Int) -> Double { total == 0 ? 1 : Double(correct) / Double(total) }

    /// The highest threshold met gives the stars.
    static func stars(accuracy: Double, _ reward: RewardConfiguration) -> Int {
        reward.starThresholds.filter { $0.minimumAccuracy <= accuracy }.max { $0.minimumAccuracy < $1.minimumAccuracy }?.stars ?? 0
    }

    static func lessonXP(correct: Int, of total: Int, replay: Bool, _ reward: RewardConfiguration) -> Int {
        func scaled(_ xp: Int) -> Int { replay ? Int((Double(xp) * reward.replayXpScale).rounded(.toNearestOrAwayFromZero)) : xp }
        return scaled(correct * reward.xpPerCorrect) + (total > 0 && correct == total ? scaled(reward.perfectLessonBonus) : 0)
    }

    /// Length of the run that ends on the latest day. One rest day in between keeps it.
    static func streak(_ days: some Sequence<LocalDay>) -> Int {
        let days = Set(days).sorted(by: >)
        var length = min(days.count, 1)
        for (later, earlier) in zip(days, days.dropFirst()) {
            guard later.number - earlier.number <= 2 else { break }
            length += 1
        }
        return length
    }
}

/// The lessons and rewards of one content version.
struct ProgressContent: Sendable {
    var lessons: [EntityID: RewardConfiguration]
    var reward: RewardConfiguration

    /// nil if the package has no reward configuration, which publishing does not allow.
    init?(_ package: ContentPackage) {
        guard let standard = package.rewardConfigurations.first else { return nil }
        let rewards = Dictionary(package.rewardConfigurations.map { ($0.id, $0) }) { first, _ in first }
        reward = standard
        lessons = Dictionary(package.lessons.map { ($0.id, $0.rewardConfigurationId.flatMap { rewards[$0] } ?? standard) }) { first, _ in first }
    }
}

struct LessonProgress: Codable, Sendable {
    var lessonID: EntityID
    var bestStars = 0
    var bestAccuracy = 0.0
    var completedCount = 0
    var xpEarned = 0
    /// Seconds since 1970.
    var firstCompletedAt: Double?
    var lastCompletedAt: Double?

    /// PostgreSQL's `integer` limit.
    static let maximumCount = Int(Int32.max)

    mutating func record(stars: Int, accuracy: Double, completions: Int, xp: Int, at date: Date?) {
        bestStars = max(bestStars, stars)
        bestAccuracy = max(bestAccuracy, accuracy)
        completedCount = min(completedCount + min(completions, Self.maximumCount), Self.maximumCount)
        xpEarned = min(xpEarned + xp, Self.maximumCount)
        if let time = date?.timeIntervalSince1970 {
            firstCompletedAt = min(firstCompletedAt ?? time, time)
            lastCompletedAt = max(lastCompletedAt ?? time, time)
        }
    }
}

/// An installation's progress while a batch of events is applied to it.
struct ProgressState: Sendable {
    var totalXP = 0
    var lessons: [EntityID: LessonProgress] = [:]
    /// `ProgressPayload.onceKey` of what has been recorded already.
    var recorded: Set<String> = []

    private(set) var changedLessons: Set<EntityID> = []
    /// Achievement key → the event that unlocked it.
    private(set) var newAchievements: [String: ProgressEvent] = [:]

    init(totalXP: Int = 0, lessons: [LessonProgress] = [], recorded: Set<String> = []) {
        self.totalXP = totalXP
        self.lessons = Dictionary(uniqueKeysWithValues: lessons.map { ($0.lessonID, $0) })
        self.recorded = recorded
    }

    /// Applies an accepted event and returns its XP, or throws and changes nothing.
    mutating func apply(_ event: ProgressEvent, _ content: ProgressContent) throws(ProgressRejection) -> Int {
        let named = [event.lessonID].compactMap(\.self) + event.importedLessons.map(\.lessonId)
        guard named.allSatisfy({ content.lessons[$0] != nil }) else { throw .unknownLesson }
        if let key = event.payload.onceKey, !recorded.insert(key).inserted {
            if case .legacyImport = event.payload { throw .alreadyImported }
            throw .alreadyRecorded
        }

        var xp = 0
        switch event.payload {
        case .exercise, .dailyGoal: break
        case .review: xp = content.reward.reviewBonus
        case .achievement(let achievement): newAchievements[achievement.achievementKey] = event
        case .lesson(let lesson):
            guard let id = event.lessonID, let reward = content.lessons[id] else { throw .unknownLesson }
            let accuracy = ProgressRules.accuracy(correct: lesson.correctCount, of: lesson.questionCount)
            var progress = lessons[id] ?? LessonProgress(lessonID: id)
            xp = ProgressRules.lessonXP(correct: lesson.correctCount, of: lesson.questionCount, replay: progress.completedCount > 0, reward)
            progress.record(stars: ProgressRules.stars(accuracy: accuracy, reward), accuracy: accuracy, completions: 1, xp: xp, at: event.occurredAt)
            lessons[id] = progress
            changedLessons.insert(id)
        case .legacyImport(let legacy):
            xp = legacy.totalXp
            for lesson in legacy.lessons {
                var progress = lessons[lesson.lessonId] ?? LessonProgress(lessonID: lesson.lessonId)
                let completions = lesson.completedAt == nil ? 0 : max(lesson.attempts, 1)
                progress.record(stars: lesson.stars, accuracy: lesson.bestAccuracy, completions: completions, xp: 0, at: lesson.completedAt?.date)
                lessons[lesson.lessonId] = progress
                changedLessons.insert(lesson.lessonId)
            }
            for key in legacy.achievementKeys ?? [] where recorded.insert(ProgressPayload.onceKey(achievement: key)).inserted {
                newAchievements[key] = event
            }
        }
        totalXP = min(totalXP + xp, LessonProgress.maximumCount)
        return xp
    }
}

private extension ProgressEvent {
    var importedLessons: [ProgressPayload.LegacyImport.Lesson] {
        if case .legacyImport(let legacy) = payload { return legacy.lessons }
        return []
    }
}
