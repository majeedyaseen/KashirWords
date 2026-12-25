#if DEBUG
import SwiftUI

/// Debug-only gallery for reviewing art, opened with `-KWGallery <page>`:
/// `words` (every word picture), `mascot`, `scenes`, `scenes2`, `markers`, `map`, `map-end`, `home`, or `home-finish` (home,
/// where opening the next lesson finishes its whole location, to review the map's reveal).
/// `exercise-<contract type>` plays a lesson made of that one exercise type and `lesson` plays a
/// whole default lesson; add `-KWMode reader` for Words mode.
/// `celebration` finishes a lesson that earns badges, meets the goal and opens a place;
/// `celebration-badges` and `celebration-place` start at those pages, `celebration-replay` earns
/// nothing. `welcome` is the first launch, `failed` and `home-error` are the two failures.
/// `grown-ups` and `goal` are the sheets. `profile` and `home-rewards` also have badges, streaks and daily goals switched on.
/// It uses the bundled words with made-up, in-memory progress; nothing is saved.
struct DesignGallery: View {
    var page: String
    var session: LearningSession
    private var finish: LessonFinish?

    static var requestedPage: String? { UserDefaults.standard.string(forKey: "KWGallery") }

    init(page: String) {
        self.page = page
        session = Self.demoSession(page: page)
        if page.hasPrefix("celebration") { finish = Self.demoFinish(page: page, session: session) }
    }

    var body: some View {
        switch page {
        case "words": words
        case "mascot": mascots
        case "scenes": scenes(Array(EnvironmentKind.allCases.prefix(3)))
        case "scenes2": scenes(Array(EnvironmentKind.allCases.suffix(3)))
        case "markers": markers
        case "map", "map-end": GalleryMap(units: demoUnits, fromEnd: page == "map-end")
        case "home-finish": NavigationStack { JourneyHomeView(session: session) }.onReceive(session.$profile, perform: finishLocation)
        case _ where page.hasPrefix("exercise-") || page == "lesson":
            PlayLessonView(pathLesson: demoUnits[page.hasSuffix("pictureRecognition") ? 0 : 1].lessons[0], session: session, route: .constant(nil))
        case _ where page.hasPrefix("celebration"): if let finish { celebration(finish) }
        case "profile": ProfileScreen(session: session)
        case "failed":
            ZStack { KashmirBackdrop(); StartupFailureView(message: "The saved progress could not be read.", retry: {}) }.foregroundStyle(KW.ink)
        case "home-error": ReadyView(session: session).task { session.lastError = "The progress could not be saved." }
        case "goal": DailyGoalSheet(session: session)
        case "grown-ups": ParentNotesView(session: session)
        case "welcome": ModeWelcomeView(session: session)
        default: NavigationStack { JourneyHomeView(session: session) }
        }
    }

    private var words: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 5), spacing: 10) {
            ForEach(session.content.words.filter { $0.visual?.kind != .numeral }) { word in
                VStack(spacing: 2) {
                    WordIllustration(word: word, size: 58)
                    Text(word.english).font(KWType.caption).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KW.meadow)
    }

    private var mascots: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 26) {
            ForEach(MascotState.allCases, id: \.self) { state in
                VStack(spacing: 4) {
                    SheenMascot(state: state, size: 116)
                    Text(state.rawValue).font(KWType.caption)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BlockTheme(.snowyMountains).ground)
    }

    private func scenes(_ kinds: [EnvironmentKind]) -> some View {
        VStack(spacing: 2) { ForEach(kinds, id: \.self) { EnvironmentScene(kind: $0) } }.ignoresSafeArea()
    }

    private var markers: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 24) {
            ForEach(LessonMapState.allCases, id: \.self) { state in
                VStack(spacing: 16) {
                    LessonMedallion(state: state, size: 110)
                    Text(state.statusText).font(KWType.label)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KW.meadow)
    }

    private func celebration(_ finish: LessonFinish) -> some View {
        ZStack {
            KashmirBackdrop()
            CelebrationView(finish: finish, cues: session.cues, hear: { _ in {} }, onNext: {}, onPath: {},
                            page: ["celebration-badges": 1, "celebration-place": 2][page] ?? 0)
        }
        .environment(\.blockTheme, BlockTheme(.village))
    }

    private static func demoFinish(page: String, session: LearningSession) -> LessonFinish? {
        func path() -> [PathUnit] { LessonPlanner().units(content: session.content, profile: session.profile, entitlements: session.entitlements) }
        let before = path()
        let lesson = before.flatMap(\.lessons)[page == "celebration-replay" ? 0 : 3]
        let answers = lesson.lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: true, isReview: $0 == 0) }
        return session.record(lessonId: lesson.id, answers: answers, memoryPerfect: true)
            .map { LessonFinish(lesson: lesson, outcome: $0, before: before, after: path(), content: session.content) }
    }

    /// All five states at once: the third lesson is in progress and the fourth is open as well.
    private var demoUnits: [PathUnit] {
        var units = LessonPlanner().units(content: session.content, profile: session.profile, entitlements: session.entitlements)
        if units.count > 1, units[1].lessons.count > 1 { units[1].lessons[1].availability = .available }
        return units
    }

    /// Records perfect results for the second location as soon as its first lesson is opened.
    private func finishLocation(_ profile: LearnerProfile) {
        let lessons = session.content.courses.flatMap(\.units)[1].lessons
        guard profile.lessonStats[lessons[0].id] != nil, profile.lessonsCompleted == 2 else { return }
        Task { @MainActor in
            guard session.profile.lessonsCompleted == 2 else { return }
            for lesson in lessons {
                _ = session.record(lessonId: lesson.id, answers: lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) })
            }
        }
    }

    private static func demoSession(page: String) -> LearningSession {
        do {
            var content = try BundledContentRepository(bundle: .main).loadActiveContent()
            if page.hasPrefix("exercise-") {
                let type = Contract.ExerciseType(rawValue: String(page.dropFirst("exercise-".count)))
                let step = Contract.ExerciseStep(type: type, questionCount: 2, difficulty: "beginner", answerChoiceCount: nil, modes: nil, config: nil)
                for unit in content.courses[0].units.indices { content.courses[0].units[unit].lessons[0].exerciseSequence = [step] }
            }
            let rewards = page.hasPrefix("celebration") || ["profile", "home-rewards"].contains(page)
            if rewards { content.features = FeatureFlags(streaks: true, badges: true, dailyGoal: true) }
            let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
            try store.setMode(UserDefaults.standard.string(forKey: "KWMode").flatMap(LearnerMode.init(rawValue:)) ?? .picture)
            let lessons = content.courses.flatMap(\.units).flatMap(\.lessons)
            if rewards { try store.setDailyGoal(content.economy.dailyGoalOptions.last) }
            let yesterday = Date(timeIntervalSinceNow: -86_400)
            for (index, lesson) in lessons.prefix(page.hasPrefix("celebration") ? 3 : 2).enumerated() {
                let answers = lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: index == 0 || $0 > 0) }
                try store.recordSession(lessonId: lesson.id, answers: answers, economy: content.economy, features: content.features,
                                        totalLessons: lessons.count, now: rewards && page != "celebration-replay" ? yesterday : Date())
            }
            if page != "home-finish", !page.hasPrefix("celebration"), lessons.count > 2 { try store.markLessonStarted(lessons[2].id) }
            let bundled = BundledAssetIndex(bundle: .main, content: content)
            return LearningSession(content: content, store: store, entitlements: ConfigEntitlementService(),
                                   assets: ContentAssetLocator(content: content, cache: AssetCache.live(), bundle: .main, bundled: bundled))
        } catch {
            fatalError("Design gallery could not load bundled content: \(error)")
        }
    }
}

private struct GalleryMap: View {
    var units: [PathUnit]
    var fromEnd: Bool
    @State private var selection: UUID?

    var body: some View {
        ScrollView {
            AdventureMapView(units: units, selection: $selection, onPlay: { _ in }, companion: { SheenMascot(state: .waving, size: 118) })
                .environment(\.sceneParallax, true)
        }
        .defaultScrollAnchor(fromEnd ? .bottom : .top)
        .ignoresSafeArea()
    }
}
#endif
