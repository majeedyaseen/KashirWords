import Foundation

struct Achievement: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String
}

enum AchievementCatalog {
    static let all: [Achievement] = [
        Achievement(id: "first-word", title: "First Word", detail: "Heard a Kashmiri word and got it."),
        Achievement(id: "first-lesson", title: "First Lesson", detail: "Finished a lesson on the path."),
        Achievement(id: "five-lessons", title: "Five Lessons", detail: "Completed five lessons."),
        Achievement(id: "perfect-lesson", title: "Perfect Lesson", detail: "Earned three stars on a lesson."),
        Achievement(id: "vocabulary-explorer", title: "Vocabulary Explorer", detail: "Practiced a wide set of words."),
        Achievement(id: "memory-master", title: "Memory Master", detail: "Matched a memory round with no misses."),
        Achievement(id: "kashmiri-champion", title: "Kashmiri Champion", detail: "Finished every lesson on the path.")
    ]

    static func find(_ id: String) -> Achievement? {
        all.first { $0.id == id }
    }
}

enum AchievementEvaluator {
    static func newlyEarned(profile: LearnerProfile, economy: EconomyConfig, totalLessons: Int) -> [String] {
        let owned = Set(profile.achievementIds)
        let learned = profile.wordStats.values.filter { $0.correct > 0 }.count
        let completed = profile.lessonStats.values.filter { $0.completedAt != nil }.count
        let perfect = profile.lessonStats.values.contains { $0.stars >= 3 }
        let checks: [(String, Bool)] = [
            ("first-word", learned >= 1),
            ("first-lesson", completed >= 1),
            ("five-lessons", completed >= max(economy.lessonMilestone, 1)),
            ("perfect-lesson", perfect),
            ("vocabulary-explorer", learned >= max(economy.explorerWordCount, 1)),
            ("memory-master", profile.memoryPerfects >= 1),
            ("kashmiri-champion", totalLessons > 0 && completed >= totalLessons)
        ]
        return checks.compactMap { id, passed in
            passed && !owned.contains(id) ? id : nil
        }
    }
}

enum ParentGate {
    static func puzzle(seed: UInt64) -> (left: Int, right: Int, answer: Int) {
        var rng = SeededGenerator(seed: seed == 0 ? 1 : seed)
        let left = Int(rng.next() % 8) + 4
        let right = Int(rng.next() % 8) + 3
        return (left, right, left + right)
    }
}
