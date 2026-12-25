import Foundation

/// A badge and what it takes. Each one is data: a measure of the profile and an amount to reach.
struct Achievement: Identifiable, Equatable, Sendable {
    enum Measure: Equatable, Sendable { case wordsLearned, lessonsCompleted, perfectLessons, perfectMemoryRounds }

    var id: String
    var title: String
    var detail: String
    var measure: Measure
    var target: Int

    func progress(in profile: LearnerProfile) -> Int {
        let value = switch measure {
        case .wordsLearned: profile.wordsLearned
        case .lessonsCompleted: profile.lessonsCompleted
        case .perfectLessons: profile.lessonStats.values.filter { $0.stars >= 3 }.count
        case .perfectMemoryRounds: profile.memoryPerfects
        }
        return min(value, target)
    }
}

/// The badges, with their amounts taken from the content's reward configuration. IDs are stored in
/// profiles and sent to the server as `achievementKey`, so they never change.
enum AchievementCatalog {
    static func all(economy: EconomyConfig, totalLessons: Int) -> [Achievement] {
        let milestone = max(economy.lessonMilestone, 1), explorer = max(economy.explorerWordCount, 1)
        var badges = [
            Achievement(id: "first-word", title: "First Word", detail: "Get your first Kashmiri word right.", measure: .wordsLearned, target: 1),
            Achievement(id: "first-lesson", title: "First Lesson", detail: "Finish a lesson on the path.", measure: .lessonsCompleted, target: 1),
            Achievement(id: "perfect-lesson", title: "Perfect Lesson", detail: "Earn three stars on a lesson.", measure: .perfectLessons, target: 1),
            Achievement(id: "memory-master", title: "Memory Master", detail: "Match a memory round with no misses.", measure: .perfectMemoryRounds, target: 1),
            Achievement(id: "five-lessons", title: milestone == 5 ? "Five Lessons" : "\(milestone) Lessons",
                        detail: "Finish \(milestone) lessons.", measure: .lessonsCompleted, target: milestone),
            Achievement(id: "vocabulary-explorer", title: "Vocabulary Explorer", detail: "Get \(explorer) different words right.", measure: .wordsLearned, target: explorer)
        ]
        if totalLessons > 0 {
            badges.append(Achievement(id: "kashmiri-champion", title: "Kashmiri Champion", detail: "Finish every lesson on the path.",
                                      measure: .lessonsCompleted, target: totalLessons))
        }
        return badges
    }

    static func newlyEarned(profile: LearnerProfile, economy: EconomyConfig, totalLessons: Int) -> [String] {
        all(economy: economy, totalLessons: totalLessons)
            .filter { !profile.achievementIds.contains($0.id) && $0.progress(in: profile) >= $0.target }
            .map(\.id)
    }
}
