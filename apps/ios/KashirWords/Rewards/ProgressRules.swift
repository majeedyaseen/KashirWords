import Foundation

/// Central scoring rules (master plan §4.6: never inside SwiftUI views). Pure: they mutate a
/// `LearnerProfile` value and return the outcome; persistence is the repository's job.
/// M5 grows this into the full RewardEngine.
enum ProgressRules {
    static func nickname(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(18))
    }

    /// A started lesson has a record without `completedAt`. Completed lessons are never reset.
    static func markStarted(profile: inout LearnerProfile, lessonId: UUID) {
        guard profile.lessonStats[lessonId] == nil else { return }
        profile.lessonStats[lessonId] = LessonStat(stars: 0, bestAccuracy: 0, xpAwarded: 0, completedAt: nil, attempts: 0)
    }

    static func recordSession(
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
            registerStreak(profile: &profile, on: now, calendar: calendar)
        }
        if features.dailyGoal {
            registerDailyXP(profile: &profile, xpEarned, on: now, calendar: calendar)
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

    private static func registerStreak(profile: inout LearnerProfile, on now: Date, calendar: Calendar) {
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

    private static func registerDailyXP(profile: inout LearnerProfile, _ xp: Int, on now: Date, calendar: Calendar) {
        let today = DayStamp.key(now, calendar: calendar)
        if profile.dailyXPDay != today {
            profile.dailyXP = 0
            profile.dailyXPDay = today
        }
        profile.dailyXP += xp
    }
}
