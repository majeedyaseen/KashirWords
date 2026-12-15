import Foundation

/// Retries for one download within a sync. Delays double each attempt.
struct RetryPolicy: Sendable {
    var maxAttempts: Int
    var initialDelay: Duration
    var sleep: @Sendable (Duration) async throws -> Void

    static let standard = RetryPolicy(maxAttempts: 3, initialDelay: .milliseconds(500)) { try await Task.sleep(for: $0) }
    static let immediate = RetryPolicy(maxAttempts: 3, initialDelay: .zero) { _ in }

    init(maxAttempts: Int, initialDelay: Duration, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.maxAttempts = max(1, maxAttempts)
        self.initialDelay = initialDelay
        self.sleep = sleep
    }

    func run<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        var delay = initialDelay
        var attempt = 1
        while true {
            do {
                return try await operation()
            } catch let error as APIError where error.isRetryable && attempt < maxAttempts {
                try await sleep(delay)
                delay *= 2
                attempt += 1
            }
        }
    }
}

enum ContentSyncFailure: Error, Equatable, Sendable {
    case network(String)
    case server(String)
    case packageChecksumMismatch
    case invalidPackage(String)
    case assetVerificationFailed(UUID)
    case storage(String)
}

enum ContentSyncResult: Equatable, Sendable {
    /// The server has nothing newer than the active package.
    case upToDate(version: Int?)
    /// A new package was verified and activated; it is used from the next launch.
    case activated(version: Int, downloadedAssets: Int)
    /// The published content needs a newer app; the current package stays active.
    case clientUpdateRequired(minimumSchemaVersion: Int)
    /// Nothing changed on disk except verified assets kept for the next attempt.
    case failed(ContentSyncFailure)
}

/// Downloads published content and activates it atomically (iOS brief §3, master plan §8).
///
/// 1. `GET /content/manifest` with the stored ETag.
/// 2. Accept only manifests this build can read (`minimumClientSchemaVersion`).
/// 3. Download the package, verify its SHA-256, decode and validate it.
/// 4. Download the assets the learner needs next (lesson-on-demand + preload), verifying size
///    and SHA-256 of each; bundled recordings with the same hash are reused.
/// 5. Stage → rename into place → switch the pointer → prune old packages → trim the cache.
///
/// Any failure before step 5 leaves the active package untouched. Verified assets stay in the
/// cache, so an interrupted sync resumes where it stopped.
actor ContentSyncService {
    private let api: APIClient
    private let store: ContentPackageStore
    private let cache: AssetCache
    private let bundled: BundledAssetIndex
    private let configuration: AppContentConfiguration
    private let retry: RetryPolicy
    private let cacheLimitBytes: Int
    private var isSyncing = false

    init(
        api: APIClient,
        store: ContentPackageStore,
        cache: AssetCache,
        bundled: BundledAssetIndex,
        configuration: AppContentConfiguration,
        retry: RetryPolicy = .standard,
        cacheLimitBytes: Int = 200 * 1024 * 1024
    ) {
        self.api = api
        self.store = store
        self.cache = cache
        self.bundled = bundled
        self.configuration = configuration
        self.retry = retry
        self.cacheLimitBytes = cacheLimitBytes
    }

    /// - Parameter completedLessonIds: lessons the learner has finished; the next lessons they
    ///   will play are preloaded before the package is activated.
    func sync(completedLessonIds: Set<UUID> = []) async -> ContentSyncResult {
        guard !isSyncing else { return .upToDate(version: store.state()?.activeVersion) }
        isSyncing = true
        defer { isSyncing = false }

        do {
            try store.removeStaging()
        } catch {
            return .failed(.storage(error.localizedDescription))
        }
        let state = store.state()

        let response: ManifestResponse
        do {
            response = try await retry.run { [api] in try await api.contentManifest(ifNoneMatch: state?.etag) }
        } catch {
            return .failed(Self.failure(from: error))
        }
        guard case .manifest(let manifest, let manifestData, let etag) = response else {
            return .upToDate(version: state?.activeVersion)
        }
        guard manifest.minimumClientSchemaVersion <= Contract.supportedSchemaVersion else {
            return .clientUpdateRequired(minimumSchemaVersion: manifest.minimumClientSchemaVersion)
        }
        if manifest.version == state?.activeVersion {
            try? store.updateETag(etag)
            return .upToDate(version: manifest.version)
        }
        // A different version, newer or older (a server-side rollback), is installed: the server
        // decides what is published.

        let packageData: Data
        do {
            packageData = try await retry.run { [api] in try await api.download(manifest.packageUrl) }
        } catch {
            return .failed(Self.failure(from: error))
        }
        if let expected = manifest.packageByteSize, expected != packageData.count {
            return .failed(.packageChecksumMismatch)
        }
        guard Checksum.matches(packageData, sha256: manifest.packageSha256) else {
            return .failed(.packageChecksumMismatch)
        }
        let content: LearningContent
        do {
            let package = try JSONDecoder().decode(Contract.ContentPackage.self, from: packageData)
            guard package.version == manifest.version else {
                throw ContentError.invalidJSON("package", "version \(package.version) does not match manifest \(manifest.version)")
            }
            content = try LocalContentRepository.content(
                from: .init(version: manifest.version, manifest: manifest, package: package),
                configuration: configuration
            )
        } catch {
            return .failed(.invalidPackage(error.localizedDescription))
        }

        let preload = Self.preloadLessons(in: content, completed: completedLessonIds)
        let required = Self.assets(in: manifest, forLessons: preload)
        let downloaded: Int
        do {
            downloaded = try await fetch(required)
        } catch {
            return .failed(Self.failure(from: error))
        }

        do {
            try store.stage(version: manifest.version, manifest: manifestData, package: packageData)
            try store.activate(version: manifest.version, etag: etag)
        } catch {
            try? store.removeStaging()
            return .failed(.storage(error.localizedDescription))
        }
        try? store.prune()
        trimCache(pinned: required)
        return .activated(version: manifest.version, downloadedAssets: downloaded)
    }

    /// Lesson-on-demand: makes sure a lesson's assets (and the next lesson's) are on the device.
    /// Returns how many were downloaded. Failures leave audio silent for the missing words.
    @discardableResult
    func prepareLesson(_ lessonId: UUID, completedLessonIds: Set<UUID> = []) async throws -> Int {
        guard let state = store.state(), let stored = try? store.load(version: state.activeVersion) else {
            return 0  // bundled content: everything is already in the app
        }
        var lessons: Set<UUID> = [lessonId]
        if let content = try? LocalContentRepository.content(from: stored, configuration: configuration) {
            lessons.formUnion(Self.preloadLessons(in: content, completed: completedLessonIds.union([lessonId])).prefix(1))
        }
        return try await fetch(Self.assets(in: stored.manifest, forLessons: lessons))
    }

    // MARK: - Policy (pure, tested directly)

    /// The next two playable lessons in path order that the learner has not completed.
    static func preloadLessons(in content: LearningContent, completed: Set<UUID>) -> [UUID] {
        Array(content.allLessons.map(\.id).filter { !completed.contains($0) }.prefix(2))
    }

    /// Assets used by the given lessons, plus assets the manifest does not tie to any lesson
    /// (their use is unknown, so they are treated as always needed).
    static func assets(in manifest: Contract.ContentManifest, forLessons lessons: some Sequence<UUID>) -> [Contract.ManifestAsset] {
        let wanted = Set(lessons)
        return manifest.assets.filter { asset in
            guard let lessonIds = asset.lessonIds, !lessonIds.isEmpty else { return true }
            return !wanted.isDisjoint(with: lessonIds)
        }
    }

    /// Playable file extension: from the MIME type when the manifest gives one, else the URL.
    static func fileExtension(for asset: Contract.ManifestAsset, url: URL?) -> String {
        switch asset.mimeType?.lowercased() {
        case "audio/mpeg": return "mp3"
        case "image/png": return "png"
        case "image/jpeg": return "jpg"
        case "image/webp": return "webp"
        default: return url?.pathExtension ?? ""
        }
    }

    // MARK: - Private

    private func fetch(_ assets: [Contract.ManifestAsset]) async throws -> Int {
        var downloaded = 0
        for asset in assets {
            try Task.checkCancellation()
            let key = AssetCache.Key(assetId: asset.id, sha256: asset.sha256)
            if cache.contains(key) || bundled.url(for: asset.id, sha256: asset.sha256) != nil {
                continue
            }
            let data = try await retry.run { [api] in try await api.download(asset.url) }
            let fileExtension = Self.fileExtension(for: asset, url: try? api.resolve(asset.url))
            do {
                try cache.install(data, for: key, byteSize: asset.byteSize, fileExtension: fileExtension)
            } catch is AssetCache.CacheError {
                throw ContentSyncFailure.assetVerificationFailed(asset.id)
            }
            downloaded += 1
        }
        return downloaded
    }

    private func trimCache(pinned: [Contract.ManifestAsset]) {
        let referenced = Set(store.retainedManifests().flatMap(\.assets).map { AssetCache.Key(assetId: $0.id, sha256: $0.sha256) })
        let pinnedKeys = Set(pinned.map { AssetCache.Key(assetId: $0.id, sha256: $0.sha256) })
        cache.trim(limitBytes: cacheLimitBytes, referenced: referenced, pinned: pinnedKeys)
    }

    private static func failure(from error: Error) -> ContentSyncFailure {
        switch error {
        case let failure as ContentSyncFailure:
            return failure
        case APIError.transport(let message):
            return .network(message)
        case let api as APIError:
            return .server(api.localizedDescription)
        case is CancellationError:
            return .network("cancelled")
        default:
            return .storage(error.localizedDescription)
        }
    }
}
