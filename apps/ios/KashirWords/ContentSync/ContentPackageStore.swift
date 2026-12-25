import Foundation

/// Downloaded content packages on disk.
///
/// ```text
/// <root>/Packages/v<N>.staging/   being written; never read by the app, removed on next sync
/// <root>/Packages/v<N>/           verified package: manifest.json + package.json
/// <root>/active.json              pointer: active + previous version, manifest ETag
/// ```
///
/// A package becomes visible in one step: the verified staging directory is renamed into place,
/// then `active.json` is replaced atomically. A crash at any point leaves the old pointer, which
/// still names a complete package. Older packages are deleted only after the new one is active,
/// and the previous one is always kept as a fallback.
struct ContentPackageStore: Sendable {
    struct State: Codable, Equatable, Sendable {
        var activeVersion: Int
        var previousVersion: Int?
        var etag: String?
        var activatedAt: Date
    }

    struct StoredPackage: Sendable {
        var version: Int
        var manifest: Contract.ContentManifest
        var package: Contract.ContentPackage
    }

    enum StoreError: Error, Equatable, LocalizedError {
        case missingPackage(Int)
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .missingPackage(let version): return "Content package v\(version) is not on this device"
            case .unreadable(let message): return "Stored content package is unreadable: \(message)"
            }
        }
    }

    let root: URL

    init(root: URL) {
        self.root = root
    }

    static func live() -> ContentPackageStore {
        ContentPackageStore(root: URL.applicationSupportDirectory.appending(path: "KashirWords/Content", directoryHint: .isDirectory))
    }

    var packagesDirectory: URL { root.appendingPathComponent("Packages", isDirectory: true) }
    var stateURL: URL { root.appendingPathComponent("active.json") }

    func directory(for version: Int) -> URL {
        packagesDirectory.appendingPathComponent("v\(version)", isDirectory: true)
    }

    func stagingDirectory(for version: Int) -> URL {
        packagesDirectory.appendingPathComponent("v\(version).staging", isDirectory: true)
    }

    // MARK: - Reading

    /// The pointer, or nil when no downloaded package was ever activated (or it is unreadable,
    /// in which case the app runs on the bundled seed and the next sync rewrites it).
    func state() -> State? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? Self.decoder.decode(State.self, from: data)
    }

    func load(version: Int) throws -> StoredPackage {
        let directory = directory(for: version)
        guard FileManager.default.fileExists(atPath: directory.path) else {
            throw StoreError.missingPackage(version)
        }
        do {
            let manifest = try JSONDecoder().decode(Contract.ContentManifest.self, from: Data(contentsOf: directory.appendingPathComponent("manifest.json")))
            let package = try JSONDecoder().decode(Contract.ContentPackage.self, from: Data(contentsOf: directory.appendingPathComponent("package.json")))
            return StoredPackage(version: version, manifest: manifest, package: package)
        } catch {
            throw StoreError.unreadable("v\(version): \(error.localizedDescription)")
        }
    }

    /// Manifests of the packages the pointer names (active first): the assets they reference
    /// must stay in the cache.
    func retainedManifests() -> [Contract.ContentManifest] {
        guard let state = state() else { return [] }
        return [state.activeVersion, state.previousVersion].compactMap { $0 }.compactMap { try? load(version: $0).manifest }
    }

    // MARK: - Writing

    /// Writes already-verified bytes into a fresh staging directory.
    func stage(version: Int, manifest: Data, package: Data) throws {
        let staging = stagingDirectory(for: version)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: staging.path) {
            try fileManager.removeItem(at: staging)
        }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        try manifest.write(to: staging.appendingPathComponent("manifest.json"), options: .atomic)
        try package.write(to: staging.appendingPathComponent("package.json"), options: .atomic)
    }

    /// Moves the staged package into place and switches the pointer. The previous active version
    /// becomes the fallback.
    func activate(version: Int, etag: String?, now: Date = Date()) throws {
        let fileManager = FileManager.default
        let final = directory(for: version)
        let current = state()
        if fileManager.fileExists(atPath: final.path) {
            // Only reachable for a version that is not active (a server rollback to an older
            // version we still hold): the freshly verified copy replaces it.
            precondition(current?.activeVersion != version, "the active package is never replaced in place")
            try fileManager.removeItem(at: final)
        }
        try fileManager.moveItem(at: stagingDirectory(for: version), to: final)

        let previous = current.map(\.activeVersion).flatMap { $0 == version ? current?.previousVersion : $0 }
        try writeState(State(activeVersion: version, previousVersion: previous, etag: etag, activatedAt: now))
    }

    /// Records a new ETag for the unchanged active package.
    func updateETag(_ etag: String?) throws {
        guard var current = state(), current.etag != etag else { return }
        current.etag = etag
        try writeState(current)
    }

    /// Deletes staging leftovers and every package other than the active and previous one.
    func prune() throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: packagesDirectory.path) else { return }
        let keep = Set([state()?.activeVersion, state()?.previousVersion].compactMap { $0 }.map { "v\($0)" })
        for entry in try fileManager.contentsOfDirectory(atPath: packagesDirectory.path) where !keep.contains(entry) {
            try fileManager.removeItem(at: packagesDirectory.appendingPathComponent(entry))
        }
    }

    /// Removes staging directories left by an interrupted sync. Complete packages are untouched.
    func removeStaging() throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: packagesDirectory.path) else { return }
        for entry in try fileManager.contentsOfDirectory(atPath: packagesDirectory.path) where entry.hasSuffix(".staging") {
            try fileManager.removeItem(at: packagesDirectory.appendingPathComponent(entry))
        }
    }

    private func writeState(_ state: State) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // `.atomic` writes a temporary file and renames it over the old pointer.
        try Self.encoder.encode(state).write(to: stateURL, options: .atomic)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
