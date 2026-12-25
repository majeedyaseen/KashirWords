import Foundation

/// Provides the content package the app should run on. Views and view models depend on this
/// protocol only.
protocol ContentRepository: Sendable {
    func loadActiveContent() throws -> LearningContent
}

/// First-install content shipped inside the app.
///
/// Prefers the canonical seed package (`SeedContent/package.json`, a copy of `contracts/seed`)
/// when the app bundle contains one; until the backend publishes it (Backend B2) it falls back to
/// the legacy V2 JSON through `LegacyContentSource`, producing the same IDs (ADR-0003).
struct BundledContentRepository: ContentRepository {
    var bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func loadActiveContent() throws -> LearningContent {
        if let url = bundle.url(forResource: "package", withExtension: "json", subdirectory: "SeedContent") {
            let package: Contract.ContentPackage
            do {
                package = try JSONDecoder().decode(Contract.ContentPackage.self, from: Data(contentsOf: url))
            } catch {
                throw ContentError.invalidJSON("SeedContent/package", error.localizedDescription)
            }
            return try ContentPackageMapper().map(package, configuration: try AppContentConfiguration.bundled(bundle))
        }
        return try LegacyContentSource().load(bundle: bundle)
    }
}

/// The content the app launches with: the active downloaded package, else the previous one,
/// else the bundled content. Launch never needs a network, and a damaged download can never
/// leave the learner without content.
struct LocalContentRepository: ContentRepository {
    let store: ContentPackageStore
    let bundled: BundledContentRepository

    func loadActiveContent() throws -> LearningContent {
        if let downloaded = loadDownloaded() {
            return downloaded
        }
        return try bundled.loadActiveContent()
    }

    func loadDownloaded() -> LearningContent? {
        guard let state = store.state(),
              let configuration = try? AppContentConfiguration.bundled(bundled.bundle) else { return nil }
        for version in [state.activeVersion, state.previousVersion].compactMap({ $0 }) {
            if let stored = try? store.load(version: version),
               let content = try? Self.content(from: stored, configuration: configuration) {
                return content
            }
        }
        return nil
    }

    /// Maps a stored package. Features and entitlements still come from the bundled
    /// configuration (`/config/*` is not synced yet); the economy comes from the package.
    static func content(from stored: ContentPackageStore.StoredPackage, configuration: AppContentConfiguration) throws -> LearningContent {
        var content = try ContentPackageMapper().map(stored.package, configuration: configuration)
        // The manifest is what the client verifies downloads against, so its checksums win.
        for asset in stored.manifest.assets {
            content.assets[asset.id] = ContentAsset(id: asset.id, kind: asset.kind, byteSize: asset.byteSize, sha256: asset.sha256, bundlePath: nil)
        }
        content.origin = .downloaded(version: stored.version)
        return content
    }
}
