import Foundation

/// Provides the content package the app should run on. Views and view models depend on this
/// protocol only; M2 adds a repository that activates downloaded packages atomically.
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
