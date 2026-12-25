import Foundation

/// What the finish of a lesson shows: the rewards, and what changed on the path.
struct LessonFinish: Equatable {
    struct OpenedPlace: Equatable {
        var kind: EnvironmentKind
        var unitTitle: String
    }

    var lessonTitle: String
    var words: [LexiconWord]
    var outcome: LessonOutcome
    var badges: [Achievement]
    var openedPlace: OpenedPlace?
    /// This lesson was the last one of the whole path.
    var pathFinished: Bool
    var next: PathLesson?

    init(lesson: PathLesson, outcome: LessonOutcome, before: [PathUnit], after: [PathUnit], content: LearningContent) {
        lessonTitle = lesson.lesson.title
        words = lesson.lesson.wordIds.compactMap { content.wordsById[$0] }
        self.outcome = outcome
        let catalog = AchievementCatalog.all(economy: content.economy(for: lesson.id), totalLessons: content.allLessons.count)
        badges = catalog.filter { outcome.newAchievements.contains($0.id) }
        let closed = Set(before.filter { !$0.isUnlocked }.map(\.id))
        openedPlace = after.enumerated().first { closed.contains($1.id) && $1.isUnlocked }
            .map { OpenedPlace(kind: $1.environment(index: $0), unitTitle: $1.title) }
        let done = { (units: [PathUnit]) in !units.isEmpty && units.allSatisfy(\.isFinished) }
        pathFinished = done(after) && !done(before)
        next = after.flatMap(\.lessons).first { $0.availability.isPlayableNext && $0.id != lesson.id }
    }
}

/// The order things happen in after a lesson. Kept apart from the views so it can be tested.
struct CelebrationScript: Equatable {
    /// One full-screen page. The learner moves on when ready.
    enum Page: Equatable { case summary, badges, place }
    enum Beat: Hashable { case title, star(Int), xp, goal, details }
    struct Step: Equatable {
        var beat: Beat
        /// Seconds after the previous beat.
        var delay: Double
        var cue: Cue?
    }

    var pages: [Page]
    var steps: [Step]

    init(_ finish: LessonFinish) {
        pages = [.summary] + (finish.badges.isEmpty ? [] : [.badges]) + (finish.openedPlace == nil ? [] : [.place])
        steps = [Step(beat: .title, delay: 0.15, cue: .lessonDone)]
        // Sheen's leap is the anticipation; each star then lands on its own.
        for star in 0..<min(max(finish.outcome.stars, 0), 3) {
            steps.append(Step(beat: .star(star + 1), delay: star == 0 ? 0.75 : 0.42, cue: .star(star + 1)))
        }
        if finish.outcome.xpEarned > 0 { steps.append(Step(beat: .xp, delay: 0.6, cue: .xp)) }
        if let goal = finish.outcome.dailyGoal {
            steps.append(Step(beat: .goal, delay: 1.2, cue: goal.justMet ? .goalMet : nil))
        }
        steps.append(Step(beat: .details, delay: 0.5, cue: nil))
    }

    var duration: Double { steps.reduce(0) { $0 + $1.delay } }
}
