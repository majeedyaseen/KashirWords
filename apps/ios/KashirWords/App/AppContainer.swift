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

    static func live(bundle: Bundle = .main) -> AppContainer {
        let configuration = AppConfiguration.bundled(bundle)
        let bundledContent = BundledContentRepository(bundle: bundle)
        let store = ContentPackageStore.live()
        let cache = AssetCache.live()
        // Index of bundled recordings, so downloaded packages reuse identical files.
        let bundledAssets = BundledAssetIndex(bundle: bundle, content: try? bundledContent.loadActiveContent())

        var sync: ContentSyncService?
        var syncAllowed = true
        #if DEBUG
        // UI tests launch with `-KWOffline YES` so they never contact whatever is on the local port.
        syncAllowed = !UserDefaults.standard.bool(forKey: "KWOffline")
        #endif
        if syncAllowed, let baseURL = configuration.apiBaseURL, let contentConfiguration = try? AppContentConfiguration.bundled(bundle) {
            sync = ContentSyncService(
                api: APIClient(baseURL: baseURL),
                store: store,
                cache: cache,
                bundled: bundledAssets,
                configuration: contentConfiguration
            )
        }
        return AppContainer(
            configuration: configuration,
            content: LocalContentRepository(store: store, bundled: bundledContent),
            makeProgress: { try SwiftDataProgressRepository.live() },
            entitlements: ConfigEntitlementService(),
            makeAssetLocator: { ContentAssetLocator(content: $0, cache: cache, bundle: bundle, bundled: bundledAssets) },
            contentSync: sync
        )
    }
}
