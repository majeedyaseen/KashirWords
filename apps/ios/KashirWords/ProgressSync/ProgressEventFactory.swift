import Foundation

/// An event waiting to be sent. `body` is the event's JSON exactly as it was first written, so a
/// repeat is always identical.
struct QueuedEvent: Equatable, Sendable {
    var id: UUID
    /// XP the learner already sees for this event and the server has not counted yet.
    var xp: Int
    var body: Data
}

/// Turns what happened on the device into contract events. Nothing here describes the learner: no
/// name, avatar or device details.
struct ProgressEventFactory {
    var occurredAt: Date
    var contentVersion: Int
    var mode: Contract.ProgressMode
    var calendar: Calendar

    init(occurredAt: Date, contentVersion: Int, mode: LearnerMode?, calendar: Calendar) {
        self.occurredAt = occurredAt
        self.contentVersion = contentVersion
        self.mode = mode == .reader ? .words : .pictures
        self.calendar = calendar
    }

    /// The learner's day, always in the calendar the contract uses.
    var localDate: String { DayStamp.key(occurredAt, calendar: calendar) }

    /// Everything one finished play-through reports, in the order it happened.
    func lesson(attemptId: UUID, lessonId: UUID, answers: [LessonAnswer], outcome: LessonOutcome) throws -> [QueuedEvent] {
        var events: [QueuedEvent] = []
        for answer in answers {
            guard let type = answer.exercise else { continue }
            events.append(try event("exerciseAnswered", lessonId: lessonId, wordId: answer.wordId, Contract.ExerciseAnsweredPayload(
                lessonAttemptId: attemptId.wire, exerciseType: type.rawValue, mode: mode, correct: answer.correct, attempt: 1
            )))
        }
        let reviewXP = outcome.xpLines.first { $0.reason == .review }?.amount ?? 0
        let lessonXP = outcome.xpEarned - reviewXP
        events.append(try event("lessonCompleted", xp: lessonXP, lessonId: lessonId, Contract.LessonCompletedPayload(
            lessonAttemptId: attemptId.wire, mode: mode, questionCount: outcome.totalCount, correctCount: outcome.correctCount,
            clientStars: outcome.stars, clientXp: lessonXP, localDate: localDate
        )))
        if reviewXP > 0 {
            // The review is part of this play-through, so it shares its ID.
            var seen = Set<UUID>()
            events.append(try event("reviewCompleted", xp: reviewXP, Contract.ReviewCompletedPayload(
                reviewSessionId: attemptId.wire, mode: mode, questionCount: outcome.reviewed.count,
                correctCount: outcome.reviewed.filter(\.correct).count,
                wordIds: outcome.reviewed.map(\.wordId).filter { seen.insert($0).inserted }.map(\.wire)
            )))
        }
        for key in outcome.newAchievements {
            events.append(try event("achievementUnlocked", Contract.AchievementUnlockedPayload(achievementKey: key)))
        }
        if let goal = outcome.dailyGoal, goal.justMet {
            events.append(try event("dailyGoalMet", Contract.DailyGoalMetPayload(localDate: localDate, goalXp: goal.goal)))
        }
        return events
    }

    /// Everything earned so far as one event: progress from before sync existed, or moving to a new
    /// installation. `nil` when there is nothing to carry over.
    /// - Parameter knownLessons: other lessons are left out, because one unknown lesson would make
    ///   the server refuse the whole event.
    func baseline(_ profile: LearnerProfile, knownLessons: Set<UUID>?) throws -> QueuedEvent? {
        let lessons = profile.lessonStats
            .filter { ($0.value.completedAt != nil || $0.value.stars > 0) && knownLessons?.contains($0.key) != false }
            .sorted { $0.key.uuidString < $1.key.uuidString }
            .prefix(500)
        guard profile.xp > 0 || !lessons.isEmpty || !profile.achievementIds.isEmpty else { return nil }
        let xp = min(max(profile.xp, 0), 1_000_000)
        return try event("legacyProgressImported", xp: xp, Contract.LegacyProgressPayload(
            totalXp: xp,
            lessons: lessons.map { id, stat in
                .init(lessonId: id.wire, stars: min(max(stat.stars, 0), 3), bestAccuracy: min(max(stat.bestAccuracy, 0), 1),
                      attempts: max(stat.attempts, 0), completedAt: stat.completedAt.map { min($0, occurredAt) })
            },
            achievementKeys: Set(profile.achievementIds).sorted()
        ))
    }

    private func event(_ type: String, xp: Int = 0, lessonId: UUID? = nil, wordId: UUID? = nil, _ payload: some Encodable) throws -> QueuedEvent {
        let id = UUID()
        let event = Contract.ProgressEvent(eventId: id.wire, type: type, occurredAt: occurredAt, contentVersion: contentVersion,
                                           lessonId: lessonId?.wire, wordId: wordId?.wire, payload: payload)
        return QueuedEvent(id: id, xp: xp, body: try Contract.progressEncoder().encode(event))
    }
}

private extension UUID {
    /// IDs are lowercase in the contract.
    var wire: String { uuidString.lowercased() }
}
