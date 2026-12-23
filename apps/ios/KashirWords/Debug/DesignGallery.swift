#if DEBUG
import SwiftUI

/// Debug-only gallery for reviewing art, opened with `-KWGallery <page>`:
/// `mascot`, `scenes`, `scenes2`, `markers`, `map`, `map-end`, `home`, or `home-finish` (home,
/// where opening the next lesson finishes its whole location, to review the map's reveal).
/// `exercise-<contract type>` plays a lesson made of that one exercise type and `lesson` plays a
/// whole default lesson; add `-KWMode reader` for Words mode.
/// It uses the bundled words with made-up, in-memory progress; nothing is saved.
struct DesignGallery: View {
    var page: String
    var session: LearningSession

    static var requestedPage: String? { UserDefaults.standard.string(forKey: "KWGallery") }

    init(page: String) {
        self.page = page
        session = Self.demoSession(page: page)
    }

    var body: some View {
        switch page {
        case "mascot": mascots
        case "scenes": scenes(Array(EnvironmentKind.allCases.prefix(3)))
        case "scenes2": scenes(Array(EnvironmentKind.allCases.suffix(3)))
        case "markers": markers
        case "map", "map-end": GalleryMap(units: demoUnits, fromEnd: page == "map-end")
        case "home-finish": NavigationStack { JourneyHomeView(session: session) }.onReceive(session.$profile, perform: finishLocation)
        case _ where page.hasPrefix("exercise-") || page == "lesson":
            PlayLessonView(pathLesson: demoUnits[page.hasSuffix("pictureRecognition") ? 0 : 1].lessons[0], session: session, route: .constant(nil))
        default: NavigationStack { JourneyHomeView(session: session) }
        }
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
        .background(KW.sky.opacity(0.5))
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
                _ = session.record(lessonId: lesson.id, answers: lesson.wordIds.map { LessonAnswer(wordId: $0, correct: true) }, economy: session.content.economy)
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
            let store = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
            try store.setMode(UserDefaults.standard.string(forKey: "KWMode").flatMap(LearnerMode.init(rawValue:)) ?? .picture)
            let lessons = content.courses.flatMap(\.units).flatMap(\.lessons)
            for (index, lesson) in lessons.prefix(2).enumerated() {
                let answers = lesson.wordIds.enumerated().map { LessonAnswer(wordId: $1, correct: index == 0 || $0 > 0) }
                try store.recordSession(lessonId: lesson.id, answers: answers, economy: content.economy)
            }
            if page != "home-finish", lessons.count > 2 { try store.markLessonStarted(lessons[2].id) }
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
