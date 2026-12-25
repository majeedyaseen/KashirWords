import Foundation

/// Small profile rules that are not rewards. XP, stars, badges, goals and streaks are decided by
/// `RewardEngine`.
enum ProgressRules {
    static func nickname(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(18))
    }

    /// A started lesson has a record without `completedAt`. Completed lessons are never reset.
    static func markStarted(profile: inout LearnerProfile, lessonId: UUID) {
        guard profile.lessonStats[lessonId] == nil else { return }
        profile.lessonStats[lessonId] = LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil, attempts: 0)
    }
}
