import Foundation

/// The app's dependencies, created once at launch and injected into view models.
/// Tests and previews build their own container with in-memory or fake implementations.
@MainActor
struct AppContainer {
    var configuration: AppConfiguration
    var content: any ContentRepository
    var makeProgress: @MainActor () throws -> any ProgressRepository
    var entitlements: any EntitlementProviding
    var makeAssetLocator: @MainActor (LearningContent) -> any AssetLocating
    /// Remote content sync; nil when the build has no API base URL (Release today) or in tests.
    var contentSync: ContentSyncService?
    /// Sends progress; nil when the build has it off or no API base URL. Events are queued either way.
    var makeProgressSync: (@MainActor (any ProgressSyncStore) -> ProgressSyncService)?

    static func live(bundle: Bundle = .main) -> AppContainer {
        let configuration = AppConfiguration.bundled(bundle)
        let bundledContent = BundledContentRepository(bundle: bundle)
        let store = ContentPackageStore.live()
        let cache = AssetCache.live()
        // Index of bundled recordings, so downloaded packages reuse identical files.
        let bundledLessons = try? bundledContent.loadActiveContent()
        let bundledAssets = BundledAssetIndex(bundle: bundle, content: bundledLessons)

        var sync: ContentSyncService?
        var online = true
        #if DEBUG
        // UI tests launch with `-KWOffline YES` so they never contact whatever is on the local port.
        online = !UserDefaults.standard.bool(forKey: "KWOffline")
        #endif
        if online, configuration.usesServedContent, let baseURL = configuration.apiBaseURL,
           let contentConfiguration = try? AppContentConfiguration.bundled(bundle) {
            sync = ContentSyncService(
                api: APIClient(baseURL: baseURL),
                store: store,
                cache: cache,
                bundled: bundledAssets,
                configuration: contentConfiguration
            )
        }
        var makeProgressSync: (@MainActor (any ProgressSyncStore) -> ProgressSyncService)?
        if online, configuration.sendsProgress, let baseURL = configuration.apiBaseURL {
            let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            makeProgressSync = {
                ProgressSyncService(api: APIClient(baseURL: baseURL), store: $0, credentials: KeychainCredentialStore(), appVersion: version)
            }
        }
        // With served content off, a package downloaded by an earlier build is not used either.
        let content: any ContentRepository = configuration.usesServedContent
            ? LocalContentRepository(store: store, bundled: bundledContent) : bundledContent
        let knownLessons = (bundledLessons?.allLessons.map(\.id)).map(Set.init)
        return AppContainer(
            configuration: configuration,
            content: content,
            makeProgress: { try SwiftDataProgressRepository.live(knownLessons: knownLessons) },
            entitlements: ConfigEntitlementService(),
            makeAssetLocator: { ContentAssetLocator(content: $0, cache: cache, bundle: bundle, bundled: bundledAssets) },
            contentSync: sync,
            makeProgressSync: makeProgressSync
        )
    }
}
