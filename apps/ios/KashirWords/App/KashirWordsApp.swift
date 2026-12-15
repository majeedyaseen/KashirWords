import SwiftUI

@main
struct KashirWordsApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

@MainActor
final class LearningSession: ObservableObject {
    let content: LearningContent
    let entitlements: EntitlementProviding
    let assets: AssetLocating
    private let store: any ProgressRepository

    @Published private(set) var profile: LearnerProfile
    @Published var lastError: String?

    init(content: LearningContent, store: any ProgressRepository, entitlements: EntitlementProviding, assets: AssetLocating) {
        self.content = content
        self.assets = assets
        self.store = store
        self.entitlements = entitlements
        profile = store.profile
    }

    func setMode(_ mode: LearnerMode) {
        do {
            try store.setMode(mode)
            profile = store.profile
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setNickname(_ name: String) {
        do {
            try store.setNickname(name)
            profile = store.profile
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setAvatar(_ avatarId: String) {
        do {
            try store.setAvatar(avatarId)
            profile = store.profile
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setDailyGoal(_ goal: Int?) {
        do {
            try store.setDailyGoal(goal)
            profile = store.profile
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Local file for a word's pronunciation, if its audio asset is available on this device.
    func audioURL(for word: LexiconWord) -> URL? {
        word.audioAssetId.flatMap(assets.localURL(for:))
    }

    func record(
        lessonId: UUID,
        answers: [LessonAnswer],
        economy: EconomyConfig,
        memoryPerfect: Bool = false
    ) -> LessonOutcome? {
        let totalLessons = content.courses.flatMap(\.units).flatMap(\.lessons).count
        do {
            let outcome = try store.recordSession(
                lessonId: lessonId,
                answers: answers,
                economy: economy,
                features: content.features,
                memoryPerfect: memoryPerfect,
                totalLessons: totalLessons
            )
            profile = store.profile
            return outcome
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case loading
        case failed(String)
        case ready(LearningSession)
    }

    @Published private(set) var phase: Phase = .loading
    private let container: AppContainer

    init(container: AppContainer = .live()) {
        self.container = container
        load()
    }

    func load() {
        phase = .loading
        do {
            let content = try container.content.loadActiveContent()
            let session = LearningSession(
                content: content,
                store: try container.makeProgress(),
                entitlements: container.entitlements,
                assets: container.makeAssetLocator(content)
            )
            phase = .ready(session)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
