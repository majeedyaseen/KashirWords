import SwiftUI

@main
struct KashirWordsApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

final class LearningSession: ObservableObject {
    let content: LearningContent
    let entitlements: EntitlementProviding
    private let store: ProgressStore

    @Published private(set) var profile: LearnerProfile
    @Published var lastError: String?

    init(content: LearningContent, store: ProgressStore, entitlements: EntitlementProviding) {
        self.content = content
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

    func record(lessonId: String, answers: [LessonAnswer], economy: EconomyConfig) -> LessonOutcome? {
        do {
            let outcome = try store.recordSession(lessonId: lessonId, answers: answers, economy: economy)
            profile = store.profile
            return outcome
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }
}

final class AppModel: ObservableObject {
    enum Phase {
        case loading
        case failed(String)
        case ready(LearningSession)
    }

    @Published private(set) var phase: Phase = .loading

    init() {
        load()
    }

    func load() {
        phase = .loading
        do {
            let content = try ContentRepository().load()
            let store = try ProgressStore(directory: try ProgressStore.applicationSupportDirectory())
            let session = LearningSession(
                content: content,
                store: store,
                entitlements: ConfigEntitlementService()
            )
            phase = .ready(session)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
