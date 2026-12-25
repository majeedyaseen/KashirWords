import Foundation

/// Everything one finished lesson earned, for the celebration to show.
struct LessonOutcome: Equatable, Sendable {
    /// Why XP was given. The amounts add up to `xpEarned`.
    struct XPLine: Equatable, Sendable, Identifiable {
        enum Reason: Equatable, Sendable { case answers, perfect, review }
        var reason: Reason
        var amount: Int
        var id: Reason { reason }
    }

    struct DailyGoal: Equatable, Sendable {
        var goal: Int
        var before: Int
        var after: Int
        /// True only for the lesson that crosses the goal.
        var justMet: Bool { before < goal && after >= goal }
    }

    var correctCount: Int
    var totalCount: Int
    var accuracy: Double
    var stars: Int
    var xpEarned: Int
    var newAchievements: [String]
    var replayed: Bool
    var streak: Int
    var xpLines: [XPLine] = []
    var dailyGoal: DailyGoal?
    /// The answers that refreshed memory, when they earned the review bonus.
    var reviewed: [LessonAnswer] = []

    var isPerfect: Bool { totalCount > 0 && correctCount == totalCount }
}

/// The only place that decides rewards (master plan §4.6). Pure and driven by the content's
/// `EconomyConfig`: it changes a `LearnerProfile` value and returns the outcome. Saving it, and
/// refusing to settle the same attempt twice, is the repository's job.
///
/// XP follows docs/API_CONTRACT.md §9, so the device and the server reach the same total:
/// - right answers × `xpPerCorrect`, plus `perfectLessonBonus` for a lesson without mistakes;
///   both scaled by `replayXpScale` once the lesson has been completed before;
/// - `reviewBonus` once per session that reviewed something (see `reviewedAnswers`).
enum RewardEngine {
    static func settle(
        profile: inout LearnerProfile,
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        features: FeatureFlags = FeatureFlags(),
        memoryPerfect: Bool = false,
        totalLessons: Int = 12,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> LessonOutcome {
        let total = answers.count
        let correct = answers.filter(\.correct).count
        // A lesson that only introduces words has nothing to get wrong.
        let accuracy = total == 0 ? 1 : Double(correct) / Double(total)
        let stars = economy.stars(forAccuracy: accuracy)
        let previous = profile.lessonStats[lessonId]
        let replayed = previous?.completedAt != nil

        let scale = replayed ? min(max(economy.replayXpScale, 0), 1) : 1
        func scaled(_ xp: Int) -> Int { Int((Double(max(xp, 0)) * scale).rounded(.toNearestOrAwayFromZero)) }
        var lines = [LessonOutcome.XPLine(reason: .answers, amount: scaled(correct * economy.xpPerCorrect))]
        if total > 0, correct == total {
            lines.append(.init(reason: .perfect, amount: scaled(economy.perfectLessonBonus)))
        }
        let reviewed = reviewedAnswers(answers, lastCompleted: previous?.completedAt, wordStats: profile.wordStats, now: now, calendar: calendar)
        let earnsReview = reviewed.contains(where: \.correct)
        if earnsReview {
            lines.append(.init(reason: .review, amount: max(economy.reviewBonus, 0)))
        }
        lines.removeAll { $0.amount == 0 }
        let xpEarned = lines.reduce(0) { $0 + $1.amount }
        profile.xp += xpEarned

        practise(answers, profile: &profile, now: now)

        var lesson = previous ?? LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil)
        lesson.stars = max(lesson.stars, stars)
        lesson.bestAccuracy = max(lesson.bestAccuracy, accuracy)
        lesson.xpAwarded += xpEarned
        lesson.completedAt = now
        lesson.attempts += 1
        profile.lessonStats[lessonId] = lesson
        if memoryPerfect { profile.memoryPerfects += 1 }

        if features.streaks { registerActiveDay(&profile, now: now, calendar: calendar) }
        let dailyGoal = features.dailyGoal ? registerDailyXP(&profile, xpEarned, now: now, calendar: calendar) : nil

        var unlocked: [String] = []
        if features.badges {
            unlocked = AchievementCatalog.newlyEarned(profile: profile, economy: economy, totalLessons: totalLessons)
            profile.achievementIds.append(contentsOf: unlocked)
        }
        return LessonOutcome(
            correctCount: correct, totalCount: total, accuracy: accuracy, stars: stars, xpEarned: xpEarned,
            newAchievements: unlocked, replayed: replayed, streak: profile.streakCount,
            xpLines: lines, dailyGoal: dailyGoal, reviewed: earnsReview ? reviewed : []
        )
    }

    /// The answers that review something; remembering one of them earns the bonus. The first time
    /// through a lesson, words from earlier lessons count. Playing a finished lesson again counts
    /// only when it really refreshes memory: a word that was due is remembered, and the lesson was
    /// last finished on an earlier day. So a lesson cannot be repeated for points.
    private static func reviewedAnswers(
        _ answers: [LessonAnswer], lastCompleted: Date?, wordStats: [UUID: WordStat], now: Date, calendar: Calendar
    ) -> [LessonAnswer] {
        guard let lastCompleted else { return answers.filter(\.isReview) }
        guard calendar.startOfDay(for: lastCompleted) < calendar.startOfDay(for: now) else { return [] }
        return answers.filter { (wordStats[$0.wordId]?.dueDate).map { $0 <= now } ?? false }
    }

    private static func practise(_ answers: [LessonAnswer], profile: inout LearnerProfile, now: Date) {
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
    }

    // MARK: Days

    /// A gentle streak counts days of learning. One day off in between is a rest day and keeps it.
    private static let longestGap = 2

    private static func registerActiveDay(_ profile: inout LearnerProfile, now: Date, calendar: Calendar) {
        let today = DayStamp.key(now, calendar: calendar)
        switch daysSince(profile.lastActiveDay, now: now, calendar: calendar) {
        case .some(...0): profile.streakCount = max(profile.streakCount, 1)
        case .some(1...longestGap): profile.streakCount = max(profile.streakCount, 1) + 1
        default: profile.streakCount = 1
        }
        profile.lastActiveDay = today
    }

    private static func registerDailyXP(_ profile: inout LearnerProfile, _ xp: Int, now: Date, calendar: Calendar) -> LessonOutcome.DailyGoal? {
        let before = dailyXP(of: profile, now: now, calendar: calendar)
        profile.dailyXP = before + xp
        profile.dailyXPDay = DayStamp.key(now, calendar: calendar)
        guard let goal = profile.dailyGoal, goal > 0 else { return nil }
        return .init(goal: goal, before: before, after: profile.dailyXP)
    }

    /// XP earned today; what was earned on another day does not count.
    static func dailyXP(of profile: LearnerProfile, now: Date = Date(), calendar: Calendar = .current) -> Int {
        profile.dailyXPDay == DayStamp.key(now, calendar: calendar) ? profile.dailyXP : 0
    }

    /// The streak as of now: 0 once it can no longer be continued. It is never announced as lost.
    static func streak(of profile: LearnerProfile, now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let days = daysSince(profile.lastActiveDay, now: now, calendar: calendar), days <= longestGap else { return 0 }
        return profile.streakCount
    }

    private static func daysSince(_ stamp: String?, now: Date, calendar: Calendar) -> Int? {
        guard let stamp, let day = DayStamp.date(stamp, calendar: calendar) else { return nil }
        return calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day
    }
}
