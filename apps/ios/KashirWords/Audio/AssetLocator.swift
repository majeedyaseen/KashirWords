import Foundation

/// Resolves an asset ID to a playable local file. Content refers to audio by asset ID only;
/// where the bytes live (app bundle today, versioned cache from M2) is this layer's concern.
protocol AssetLocating: Sendable {
    func localURL(for assetId: UUID) -> URL?
}

/// Finds bundled seed assets (the 61 legacy MP3s) by the bundle path recorded in the content.
struct BundleAssetLocator: AssetLocating {
    let bundle: Bundle
    let paths: [UUID: String]

    init(bundle: Bundle = .main, content: LearningContent) {
        self.bundle = bundle
        self.paths = content.assets.compactMapValues(\.bundlePath)
    }

    func localURL(for assetId: UUID) -> URL? {
        guard let path = paths[assetId] else { return nil }
        return Self.url(forBundlePath: path, in: bundle)
    }

    static func url(forBundlePath resourcePath: String, in bundle: Bundle) -> URL? {
        if let direct = bundle.url(forResource: resourcePath, withExtension: nil) {
            return direct
        }
        let nsPath = resourcePath as NSString
        let fileName = nsPath.lastPathComponent as NSString
        let subdirectory = nsPath.deletingLastPathComponent
        let ext = fileName.pathExtension
        if let nested = bundle.url(
            forResource: fileName.deletingPathExtension,
            withExtension: ext.isEmpty ? nil : ext,
            subdirectory: subdirectory.isEmpty ? nil : subdirectory
        ) {
            return nested
        }
        if let path = bundle.path(forResource: resourcePath, ofType: nil) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
