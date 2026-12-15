import CryptoKit
import Foundation

enum Checksum {
    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func matches(_ data: Data, sha256 expected: String) -> Bool {
        sha256Hex(data) == expected.lowercased()
    }
}

/// Versioned file cache for downloaded assets, keyed by asset ID + SHA-256 (never by URL):
/// `<root>/<asset-id>/<sha256>.<ext>`. A replaced recording gets a new hash, so it never
/// overwrites the file an older package still points to.
struct AssetCache: Sendable {
    enum CacheError: Error, Equatable, LocalizedError {
        case sizeMismatch(assetId: UUID, expected: Int, actual: Int)
        case checksumMismatch(assetId: UUID)

        var errorDescription: String? {
            switch self {
            case .sizeMismatch(let id, let expected, let actual):
                return "Asset \(id) is \(actual) bytes, expected \(expected)"
            case .checksumMismatch(let id):
                return "Asset \(id) failed its SHA-256 check"
            }
        }
    }

    struct Key: Hashable, Sendable {
        var assetId: UUID
        var sha256: String

        init(assetId: UUID, sha256: String) {
            self.assetId = assetId
            self.sha256 = sha256.lowercased()
        }
    }

    let root: URL

    init(root: URL) {
        self.root = root
    }

    static func live() -> AssetCache {
        AssetCache(root: URL.applicationSupportDirectory.appending(path: "KashirWords/Content/Assets", directoryHint: .isDirectory))
    }

    /// The cached file for this exact asset version, if present.
    func url(for key: Key) -> URL? {
        let directory = directory(for: key.assetId)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return nil }
        guard let name = names.first(where: { ($0 as NSString).deletingPathExtension == key.sha256 }) else { return nil }
        return directory.appendingPathComponent(name)
    }

    func contains(_ key: Key) -> Bool {
        url(for: key) != nil
    }

    /// Verifies size and SHA-256, then writes the file atomically. Nothing unverified is ever
    /// stored, so a cached file is always safe to play.
    @discardableResult
    func install(_ data: Data, for key: Key, byteSize: Int?, fileExtension: String) throws -> URL {
        if let byteSize, data.count != byteSize {
            throw CacheError.sizeMismatch(assetId: key.assetId, expected: byteSize, actual: data.count)
        }
        guard Checksum.matches(data, sha256: key.sha256) else {
            throw CacheError.checksumMismatch(assetId: key.assetId)
        }
        let directory = directory(for: key.assetId)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = fileExtension.isEmpty ? key.sha256 : "\(key.sha256).\(fileExtension)"
        let url = directory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Marks a file as recently used, for least-recently-used eviction.
    func touch(_ url: URL, now: Date = Date()) {
        try? FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
    }

    var totalBytes: Int {
        entries().reduce(0) { $0 + $1.size }
    }

    /// Keeps the cache within `limitBytes`:
    /// 1. deletes every file no retained package references (`referenced`);
    /// 2. if still over the limit, evicts referenced files least recently used first, except
    ///    `pinned` ones (the assets the learner needs next). Evicted assets download again on
    ///    demand; missing audio falls back to silence, never a crash.
    @discardableResult
    func trim(limitBytes: Int, referenced: Set<Key>, pinned: Set<Key>) -> [Key] {
        var removed: [Key] = []
        var kept: [(key: Key, url: URL, size: Int, used: Date)] = []
        for entry in entries() {
            if referenced.contains(entry.key) {
                kept.append(entry)
            } else if (try? FileManager.default.removeItem(at: entry.url)) != nil {
                removed.append(entry.key)
            }
        }
        var total = kept.reduce(0) { $0 + $1.size }
        for entry in kept.sorted(by: { $0.used < $1.used }) where total > limitBytes && !pinned.contains(entry.key) {
            if (try? FileManager.default.removeItem(at: entry.url)) != nil {
                total -= entry.size
                removed.append(entry.key)
            }
        }
        removeEmptyDirectories()
        return removed
    }

    private func directory(for assetId: UUID) -> URL {
        root.appendingPathComponent(assetId.uuidString.lowercased(), isDirectory: true)
    }

    private func entries() -> [(key: Key, url: URL, size: Int, used: Date)] {
        let fileManager = FileManager.default
        guard let ids = try? fileManager.contentsOfDirectory(atPath: root.path) else { return [] }
        var result: [(key: Key, url: URL, size: Int, used: Date)] = []
        for idName in ids {
            guard let assetId = UUID(uuidString: idName) else { continue }
            let directory = root.appendingPathComponent(idName, isDirectory: true)
            for name in (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? [] {
                let url = directory.appendingPathComponent(name)
                let attributes = try? fileManager.attributesOfItem(atPath: url.path)
                result.append((
                    key: Key(assetId: assetId, sha256: (name as NSString).deletingPathExtension),
                    url: url,
                    size: (attributes?[.size] as? NSNumber)?.intValue ?? 0,
                    used: attributes?[.modificationDate] as? Date ?? .distantPast
                ))
            }
        }
        return result
    }

    private func removeEmptyDirectories() {
        let fileManager = FileManager.default
        for idName in (try? fileManager.contentsOfDirectory(atPath: root.path)) ?? [] {
            let directory = root.appendingPathComponent(idName, isDirectory: true)
            if (try? fileManager.contentsOfDirectory(atPath: directory.path))?.isEmpty == true {
                try? fileManager.removeItem(at: directory)
            }
        }
    }
}
