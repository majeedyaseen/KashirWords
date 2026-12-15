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

    static func live(bundle: Bundle = .main) -> AppContainer {
        AppContainer(
            configuration: .bundled(bundle),
            content: BundledContentRepository(bundle: bundle),
            makeProgress: { try SwiftDataProgressRepository.live() },
            entitlements: ConfigEntitlementService(),
            makeAssetLocator: { BundleAssetLocator(bundle: bundle, content: $0) }
        )
    }
}
