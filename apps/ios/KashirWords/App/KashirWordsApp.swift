import SwiftUI

@main
struct KashirWordsApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                // Unit tests build their own dependencies; the host app stays idle.
                Color.clear
            } else if let page = DesignGallery.requestedPage {
                DesignGallery(page: page)
            } else {
                RootView()
            }
            #else
            RootView()
            #endif
        }
    }
}

@MainActor
final class LearningSession: ObservableObject {
    let content: LearningContent
    let entitlements: EntitlementProviding
    let assets: AssetLocating
    let cues: any CuePlaying
    private let store: any ProgressRepository
    private let contentSync: ContentSyncService?
    private let progressSync: ProgressSyncService?

    @Published private(set) var profile: LearnerProfile
    @Published var lastError: String?

    init(
        content: LearningContent,
        store: any ProgressRepository,
        entitlements: EntitlementProviding,
        assets: AssetLocating,
        cues: any CuePlaying = CuePlayer(),
        contentSync: ContentSyncService? = nil,
        progressSync: ProgressSyncService? = nil
    ) {
        self.content = content
        self.contentSync = contentSync
        self.progressSync = progressSync
        self.assets = assets
        self.cues = cues
        self.store = store
        self.entitlements = entitlements
        profile = store.profile
        progressSync?.onChange = { [weak self] in
            guard let self, profile != self.store.profile else { return }
            profile = self.store.profile
        }
    }

    /// Sends waiting progress in the background, if this build does and a pause is not running.
    func syncProgress() {
        progressSync?.syncIfDue()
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

    /// Called when a lesson opens, so the map can show it as in progress.
    func startLesson(_ lessonId: UUID) {
        do {
            try store.markLessonStarted(lessonId)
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

    /// Downloads a lesson's missing audio when the active content is a downloaded package.
    /// Offline, the lesson still plays; words without local audio are silent.
    func prepareAssets(for lessonId: UUID) async {
        guard let contentSync, case .downloaded = content.origin else { return }
        _ = try? await contentSync.prepareLesson(lessonId, completedLessonIds: profile.completedLessonIds)
    }

    /// Local file for a word's pronunciation, if its audio asset is available on this device.
    func audioURL(for word: LexiconWord) -> URL? {
        word.audioAssetId.flatMap(assets.localURL(for:))
    }

    /// Rewards a finished play-through, using the lesson's own reward configuration.
    func record(attemptId: UUID = UUID(), lessonId: UUID, answers: [LessonAnswer], memoryPerfect: Bool = false) -> LessonOutcome? {
        do {
            let outcome = try store.recordSession(
                attemptId: attemptId,
                lessonId: lessonId,
                answers: answers,
                economy: content.economy(for: lessonId),
                features: content.features,
                memoryPerfect: memoryPerfect,
                totalLessons: content.allLessons.count,
                contentVersion: content.contentVersion
            )
            profile = store.profile
            syncProgress()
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
    /// Outcome of the last background content sync (nil until one finishes or when sync is off).
    @Published private(set) var lastSync: ContentSyncResult?
    private let container: AppContainer
    private var syncTask: Task<Void, Never>?

    init(container: AppContainer = .live()) {
        self.container = container
        load()
    }

    func load() {
        phase = .loading
        do {
            let content = try container.content.loadActiveContent()
            let progress = try container.makeProgress()
            let session = LearningSession(
                content: content,
                store: progress,
                entitlements: container.entitlements,
                assets: container.makeAssetLocator(content),
                contentSync: container.contentSync,
                progressSync: (progress as? any ProgressSyncStore).flatMap { store in container.makeProgressSync?(store) }
            )
            phase = .ready(session)
            startContentSync(completed: session.profile.completedLessonIds)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Checks for new content in the background. A newly activated package is used from the next
    /// launch, so a lesson in progress never changes underneath the learner.
    private func startContentSync(completed: Set<UUID>) {
        guard let sync = container.contentSync, syncTask == nil else { return }
        syncTask = Task { [weak self] in
            let result = await sync.sync(completedLessonIds: completed)
            self?.lastSync = result
        }
    }

    /// Waits for the launch sync (tests and diagnostics).
    func waitForContentSync() async {
        await syncTask?.value
    }
}
