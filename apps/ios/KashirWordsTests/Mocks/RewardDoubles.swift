import Foundation
@testable import KashirWords

/// Test double: remembers cues instead of playing them.
@MainActor
final class CueRecorder: CuePlaying {
    private(set) var played: [Cue] = []
    func play(_ cue: Cue) { played.append(cue) }
}

/// Test double: a progress store whose saves can be made to fail.
@MainActor
final class FlakyProgress: ProgressRepository {
    struct SaveFailed: Error {}
    let base: SwiftDataProgressRepository
    var failing = false

    init(base: SwiftDataProgressRepository) { self.base = base }

    var profile: LearnerProfile { base.profile }
    private func check() throws { if failing { throw SaveFailed() } }
    func setMode(_ mode: LearnerMode) throws { try check(); try base.setMode(mode) }
    func setNickname(_ name: String) throws { try check(); try base.setNickname(name) }
    func setAvatar(_ avatarId: String) throws { try check(); try base.setAvatar(avatarId) }
    func setDailyGoal(_ goal: Int?) throws { try check(); try base.setDailyGoal(goal) }
    func markLessonStarted(_ lessonId: UUID) throws { try check(); try base.markLessonStarted(lessonId) }
    func recordSession(attemptId: UUID, lessonId: UUID, answers: [LessonAnswer], economy: EconomyConfig, features: FeatureFlags,
                       memoryPerfect: Bool, totalLessons: Int, contentVersion: Int, now: Date, calendar: Calendar) throws -> LessonOutcome {
        try check()
        return try base.recordSession(attemptId: attemptId, lessonId: lessonId, answers: answers, economy: economy, features: features,
                                      memoryPerfect: memoryPerfect, totalLessons: totalLessons, contentVersion: contentVersion, now: now, calendar: calendar)
    }
}
