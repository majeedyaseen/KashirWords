import Foundation

/// The assets shipped inside the app (the 61 legacy MP3s), by asset ID.
///
/// A downloaded package that still references a bundled recording (same ADR-0003 asset ID and
/// the same SHA-256) uses the bundled file instead of downloading it again.
struct BundledAssetIndex: Sendable {
    let urls: [UUID: URL]

    init(urls: [UUID: URL]) {
        self.urls = urls
    }

    init(bundle: Bundle, content: LearningContent?) {
        var urls: [UUID: URL] = [:]
        for (id, asset) in content?.assets ?? [:] {
            if let path = asset.bundlePath, let url = BundleAssetLocator.url(forBundlePath: path, in: bundle) {
                urls[id] = url
            }
        }
        self.urls = urls
    }

    /// The bundled file for this asset if its bytes have exactly this SHA-256.
    func url(for assetId: UUID, sha256: String) -> URL? {
        guard let url = urls[assetId], let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              Checksum.matches(data, sha256: sha256) else {
            return nil
        }
        return url
    }
}

/// Resolves asset IDs for any content origin: the verified cache first, then the app bundle.
/// Returns nil when the bytes are not on this device; callers fall back to silence.
struct ContentAssetLocator: AssetLocating {
    let content: LearningContent
    let cache: AssetCache
    let bundle: Bundle
    let bundled: BundledAssetIndex

    func localURL(for assetId: UUID) -> URL? {
        guard let asset = content.assets[assetId] else { return nil }
        guard let sha256 = asset.sha256 else {
            // Bundled legacy content carries no checksums; its paths point into the app bundle.
            return asset.bundlePath.flatMap { BundleAssetLocator.url(forBundlePath: $0, in: bundle) }
        }
        let key = AssetCache.Key(assetId: assetId, sha256: sha256)
        if let cached = cache.url(for: key) {
            cache.touch(cached)
            return cached
        }
        return bundled.url(for: assetId, sha256: sha256)
    }
}
