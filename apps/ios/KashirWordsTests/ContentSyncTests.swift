import XCTest
@testable import KashirWords

/// iOS M2: remote content sync against a mocked HTTP server (`Mocks/MockURLProtocol.swift`).
/// Packages are built from the 61 legacy entries only; "changed recordings" are opaque test
/// bytes, never real or invented Kashmiri audio.
final class ContentSyncTests: XCTestCase {
    private var fixture: SyncFixture!

    override func setUpWithError() throws {
        fixture = try SyncFixture()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: fixture.root)
        MockURLProtocol.server = nil
    }

    // MARK: - Offline launch

    @MainActor
    func testOfflineLaunchRunsOnBundledContentAndSyncFailsQuietly() async throws {
        fixture.server.on("/v1/content/manifest", .failure(.notConnectedToInternet))
        let model = AppModel(container: try fixture.container())
        guard case .ready(let session) = model.phase else { return XCTFail("\(model.phase)") }
        XCTAssertEqual(session.content.origin, .bundled)
        XCTAssertEqual(session.content.words.count, 61)
        XCTAssertNotNil(session.audioURL(for: session.content.words[0]), "bundled audio plays offline")

        await model.waitForContentSync()
        guard case .failed(.network) = model.lastSync else { return XCTFail("\(String(describing: model.lastSync))") }
        // 3 attempts by RetryPolicy; URLSession may also retry a failed GET once on its own.
        XCTAssertGreaterThanOrEqual(fixture.server.requestCount("/v1/content/manifest"), 3, "retried, then gave up")
        XCTAssertNil(fixture.store.state())
    }

    @MainActor
    func testOfflineLaunchAfterAnUpdateUsesTheDownloadedPackage() async throws {
        try fixture.publish(version: 5)
        _ = await fixture.service().sync()
        fixture.server.on("/v1/content/manifest", .failure(.notConnectedToInternet))

        let model = AppModel(container: try fixture.container())
        guard case .ready(let session) = model.phase else { return XCTFail("\(model.phase)") }
        XCTAssertEqual(session.content.origin, .downloaded(version: 5))
        XCTAssertEqual(session.content.words.count, 61)
        XCTAssertNotNil(session.audioURL(for: session.content.words[0]))
    }

    // MARK: - Activation

    func testSyncActivatesAVerifiedPackageAndReusesBundledRecordings() async throws {
        try fixture.publish(version: 5)
        let result = await fixture.service().sync()
        XCTAssertEqual(result, .activated(version: 5, downloadedAssets: 0))
        XCTAssertFalse(fixture.server.requestedPaths.contains { $0.hasPrefix("/v1/assets/") },
                       "identical bundled MP3s are not downloaded again")

        XCTAssertEqual(fixture.store.state()?.activeVersion, 5)
        XCTAssertEqual(fixture.store.state()?.etag, "\"v5\"")
        let content = try fixture.repository().loadActiveContent()
        XCTAssertEqual(content.origin, .downloaded(version: 5))
        XCTAssertEqual(content.words.map(\.id), fixture.legacy.words.map(\.id))
        let brinjal = try XCTUnwrap(content.words.first { $0.legacyKey == "vegetables.brinjal" })
        let url = try XCTUnwrap(fixture.locator(content).localURL(for: try XCTUnwrap(brinjal.audioAssetId)))
        XCTAssertTrue(url.path.contains(".app/"), "served from the app bundle: \(url.path)")
    }

    func testAChangedRecordingIsDownloadedVerifiedAndPreferred() async throws {
        let word = fixture.legacy.wordsById[fixture.legacy.allLessons[0].wordIds[0]]!
        let audioId = try XCTUnwrap(word.audioAssetId)
        let bytes = Data("test-bytes-standing-in-for-a-new-recording".utf8)
        try fixture.publish(version: 5, assetBytes: [audioId: bytes])

        let result = await fixture.service().sync()
        XCTAssertEqual(result, .activated(version: 5, downloadedAssets: 1))
        let content = try fixture.repository().loadActiveContent()
        let url = try XCTUnwrap(fixture.locator(content).localURL(for: audioId))
        XCTAssertTrue(url.path.hasPrefix(fixture.cache.root.path))
        XCTAssertEqual(url.pathExtension, "mp3")
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testUnchangedManifestIsNotDownloadedAgain() async throws {
        try fixture.publish(version: 5)
        let service = fixture.service()
        _ = await service.sync()
        fixture.server.reset()
        fixture.server.on("/v1/content/manifest", .status(304))

        let result = await service.sync()
        XCTAssertEqual(result, .upToDate(version: 5))
        XCTAssertEqual(fixture.server.requests.first?.value(forHTTPHeaderField: "If-None-Match"), "\"v5\"")
        XCTAssertEqual(fixture.server.requestedPaths, ["/v1/content/manifest"])
    }

    func testSameVersionWithoutETagSupportIsUpToDate() async throws {
        try fixture.publish(version: 5)
        let service = fixture.service()
        _ = await service.sync()
        fixture.server.reset()
        let result1 = await service.sync()
        XCTAssertEqual(result1, .upToDate(version: 5))
        XCTAssertEqual(fixture.server.requestedPaths, ["/v1/content/manifest"])
    }

    // MARK: - Checksums and validation keep the last valid package

    func testBadPackageChecksumKeepsTheLastValidPackage() async throws {
        try fixture.publish(version: 5)
        let service = fixture.service()
        _ = await service.sync()

        try fixture.publish(version: 6, packageSha256: String(repeating: "0", count: 64))
        let result2 = await service.sync()
        XCTAssertEqual(result2, .failed(.packageChecksumMismatch))
        XCTAssertEqual(fixture.store.state()?.activeVersion, 5)
        XCTAssertEqual(try fixture.packageDirectories(), ["v5"])
        XCTAssertEqual(try fixture.repository().loadActiveContent().origin, .downloaded(version: 5))
    }

    func testPackageByteSizeIsCheckedWhenTheManifestGivesIt() async throws {
        try fixture.publish(version: 5, packageByteSize: 1)
        let result = await fixture.service().sync()
        XCTAssertEqual(result, .failed(.packageChecksumMismatch))
        XCTAssertNil(fixture.store.state())
    }

    func testCachedFileExtensionComesFromTheMIMETypeWhenGiven() {
        let asset = Contract.ManifestAsset(id: UUID(), kind: .audio, byteSize: 1, sha256: "", url: "https://cdn.example.test/blob")
        XCTAssertEqual(ContentSyncService.fileExtension(for: asset, url: URL(string: asset.url)), "")
        var mp3 = asset
        mp3.mimeType = "audio/mpeg"
        XCTAssertEqual(ContentSyncService.fileExtension(for: mp3, url: URL(string: asset.url)), "mp3")
    }

    func testBadAssetChecksumIsNotActivatedOrCached() async throws {
        try fixture.publish(version: 5)
        let service = fixture.service()
        _ = await service.sync()

        let audioId = try XCTUnwrap(fixture.legacy.wordsById[fixture.legacy.allLessons[0].wordIds[0]]?.audioAssetId)
        try fixture.publish(version: 6, assetBytes: [audioId: Data("expected".utf8)], servedBytes: [audioId: Data("tampered".utf8)])
        let result3 = await service.sync()
        XCTAssertEqual(result3, .failed(.assetVerificationFailed(audioId)))
        XCTAssertEqual(fixture.store.state()?.activeVersion, 5)
        XCTAssertEqual(fixture.cache.totalBytes, 0)
        XCTAssertEqual(try fixture.packageDirectories(), ["v5"])
    }

    func testStructurallyBrokenPackageIsRejected() async throws {
        var package = ContentContractTests.contractPackage(from: fixture.legacy)
        package.version = 5
        package.lessons[0].wordIds.append(UUID())
        try fixture.publish(version: 5, package: package)

        guard case .failed(.invalidPackage) = await fixture.service().sync() else { return XCTFail() }
        XCTAssertNil(fixture.store.state())
        XCTAssertEqual(try fixture.repository().loadActiveContent().origin, .bundled)
    }

    func testPackageThatNeedsANewerAppIsNotDownloaded() async throws {
        try fixture.publish(version: 5, minimumClientSchemaVersion: Contract.supportedSchemaVersion + 1)
        let result4 = await fixture.service().sync()
        XCTAssertEqual(result4, .clientUpdateRequired(minimumSchemaVersion: Contract.supportedSchemaVersion + 1))
        XCTAssertEqual(fixture.server.requestedPaths, ["/v1/content/manifest"])
        XCTAssertNil(fixture.store.state())
    }

    func testServerErrorsAreRetriedThenReported() async throws {
        fixture.server.on("/v1/content/manifest", .status(503, body: Data(#"{"code":"unavailable","message":"maintenance"}"#.utf8)))
        guard case .failed(.server(let message)) = await fixture.service().sync() else { return XCTFail() }
        XCTAssertTrue(message.contains("503") && message.contains("maintenance"), message)
        XCTAssertEqual(fixture.server.requestCount("/v1/content/manifest"), 3)
    }

    // MARK: - Interrupted downloads

    func testInterruptedDownloadResumesWithoutRefetchingVerifiedAssets() async throws {
        let ids = fixture.legacy.allLessons[0].wordIds.prefix(3).compactMap { fixture.legacy.wordsById[$0]?.audioAssetId }
        XCTAssertEqual(ids.count, 3)
        let bytes = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, Data("test-recording-\($0)".utf8)) })
        try fixture.publish(version: 5, assetBytes: bytes)
        // Manifest order decides fetch order; break the second asset for the whole first sync.
        let order = try fixture.manifest().assets.map(\.id).filter(ids.contains)
        fixture.server.on("/v1/assets/\(order[1].uuidString).mp3", .failure(.networkConnectionLost))

        let service = fixture.service()
        guard case .failed(.network) = await service.sync() else { return XCTFail() }
        XCTAssertNil(fixture.store.state(), "nothing activated")
        XCTAssertTrue(try fixture.packageDirectories().isEmpty)
        XCTAssertEqual(fixture.cache.totalBytes, bytes[order[0]]!.count, "the verified first asset is kept")

        fixture.server.on("/v1/assets/\(order[1].uuidString).mp3", .json(bytes[order[1]]!))
        let result5 = await service.sync()
        XCTAssertEqual(result5, .activated(version: 5, downloadedAssets: 2))
        XCTAssertEqual(fixture.server.requestCount("/v1/assets/\(order[0].uuidString).mp3"), 1, "not downloaded twice")
    }

    func testATransientFailureIsRetriedWithinTheSameSync() async throws {
        let audioId = try XCTUnwrap(fixture.legacy.wordsById[fixture.legacy.allLessons[0].wordIds[0]]?.audioAssetId)
        let bytes = Data("test-recording".utf8)
        try fixture.publish(version: 5, assetBytes: [audioId: bytes])
        fixture.server.on("/v1/assets/\(audioId.uuidString).mp3", .failure(.timedOut), .json(bytes))
        let result6 = await fixture.service().sync()
        XCTAssertEqual(result6, .activated(version: 5, downloadedAssets: 1))
    }

    func testStagingLeftByACrashIsDiscarded() async throws {
        try fixture.publish(version: 5)
        let service = fixture.service()
        _ = await service.sync()
        let staging = fixture.store.stagingDirectory(for: 6)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data("half-written".utf8).write(to: staging.appendingPathComponent("package.json"))

        let result7 = await service.sync()
        XCTAssertEqual(result7, .upToDate(version: 5))
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
        XCTAssertEqual(try fixture.repository().loadActiveContent().origin, .downloaded(version: 5))
    }

    // MARK: - Keep last valid, prune, rollback

    func testOnlyActiveAndPreviousPackagesAreKeptAndEachIsAFallback() async throws {
        let service = fixture.service()
        for version in 5...7 {
            try fixture.publish(version: version)
            let result8 = await service.sync()
            XCTAssertEqual(result8, .activated(version: version, downloadedAssets: 0))
        }
        XCTAssertEqual(try fixture.packageDirectories(), ["v6", "v7"])
        XCTAssertEqual(fixture.store.state()?.previousVersion, 6)

        try Data("{".utf8).write(to: fixture.store.directory(for: 7).appendingPathComponent("package.json"))
        XCTAssertEqual(try fixture.repository().loadActiveContent().origin, .downloaded(version: 6))
        try FileManager.default.removeItem(at: fixture.store.directory(for: 6))
        XCTAssertEqual(try fixture.repository().loadActiveContent().origin, .bundled)
    }

    func testServerRollbackToAnOlderVersionIsActivated() async throws {
        let service = fixture.service()
        for version in [6, 7] {
            try fixture.publish(version: version)
            _ = await service.sync()
        }
        try fixture.publish(version: 6)
        let result9 = await service.sync()
        XCTAssertEqual(result9, .activated(version: 6, downloadedAssets: 0))
        XCTAssertEqual(fixture.store.state()?.activeVersion, 6)
        XCTAssertEqual(fixture.store.state()?.previousVersion, 7)
        XCTAssertEqual(try fixture.packageDirectories(), ["v6", "v7"])
    }

    // MARK: - Lesson-on-demand and cache size

    func testOnlyTheNextLessonsArePreloadedAndOthersDownloadOnDemand() async throws {
        let lessons = fixture.legacy.allLessons
        let firstLesson = Set(lessons[0].wordIds)
        let laterWord = try XCTUnwrap(lessons[5].wordIds.first { !firstLesson.contains($0) && !lessons[1].wordIds.contains($0) })
        let laterAudio = try XCTUnwrap(fixture.legacy.wordsById[laterWord]?.audioAssetId)
        try fixture.publish(version: 5, assetBytes: [laterAudio: Data("test-recording-later".utf8)])

        let service = fixture.service()
        let result10 = await service.sync()
        XCTAssertEqual(result10, .activated(version: 5, downloadedAssets: 0))
        XCTAssertEqual(ContentSyncService.preloadLessons(in: fixture.legacy, completed: [lessons[0].id]), [lessons[1].id, lessons[2].id])

        let content = try fixture.repository().loadActiveContent()
        XCTAssertNil(fixture.locator(content).localURL(for: laterAudio), "not on device yet: silent, not a crash")
        let result11 = try await service.prepareLesson(lessons[5].id)
        XCTAssertEqual(result11, 1)
        XCTAssertNotNil(fixture.locator(content).localURL(for: laterAudio))
        let result12 = try await service.prepareLesson(lessons[5].id)
        XCTAssertEqual(result12, 0)
    }

    func testCacheTrimDropsUnreferencedThenLeastRecentlyUsedButNeverPinned() throws {
        let cache = fixture.cache
        func put(_ name: String, used: TimeInterval) throws -> AssetCache.Key {
            let data = Data(repeating: UInt8(name.count), count: 100) + Data(name.utf8)
            let key = AssetCache.Key(assetId: UUID(), sha256: Checksum.sha256Hex(data))
            cache.touch(try cache.install(data, for: key, byteSize: data.count, fileExtension: "mp3"), now: Date(timeIntervalSince1970: used))
            return key
        }
        let orphan = try put("orphan", used: 4)
        let old = try put("old", used: 1)
        let pinnedOld = try put("pinned", used: 0)
        let recent = try put("recent", used: 3)

        let removed = cache.trim(limitBytes: 230, referenced: [old, pinnedOld, recent], pinned: [pinnedOld])
        XCTAssertEqual(Set(removed), [orphan, old])
        XCTAssertTrue(cache.contains(pinnedOld))
        XCTAssertTrue(cache.contains(recent))
        XCTAssertLessThanOrEqual(cache.totalBytes, 230)
    }

    func testCacheRejectsWrongSizeOrHash() throws {
        let data = Data("abc".utf8)
        let key = AssetCache.Key(assetId: UUID(), sha256: Checksum.sha256Hex(data))
        XCTAssertThrowsError(try fixture.cache.install(data, for: key, byteSize: 4, fileExtension: ""))
        XCTAssertThrowsError(try fixture.cache.install(Data("abd".utf8), for: key, byteSize: 3, fileExtension: ""))
        XCTAssertFalse(fixture.cache.contains(key))
        XCTAssertNoThrow(try fixture.cache.install(data, for: AssetCache.Key(assetId: key.assetId, sha256: key.sha256.uppercased()), byteSize: 3, fileExtension: ""))
        XCTAssertTrue(fixture.cache.contains(key))
    }

    // MARK: - API client

    func testAPIClientResolvesServerURLsSafely() throws {
        let api = fixture.api
        XCTAssertEqual(try api.resolve("assets/a.mp3").absoluteString, "http://localhost:8080/v1/assets/a.mp3")
        XCTAssertEqual(try api.resolve("/media/a.mp3").absoluteString, "http://localhost:8080/media/a.mp3")
        XCTAssertEqual(try api.resolve("https://cdn.example.test/a.mp3").absoluteString, "https://cdn.example.test/a.mp3")
        XCTAssertThrowsError(try api.resolve("file:///etc/passwd"))
        XCTAssertThrowsError(try api.resolve("ftp://example.test/a"))
    }

    func testAPIClientDecodesTheContractErrorBody() async throws {
        fixture.server.on("/v1/content/manifest", .status(404, body: Data(#"{"code":"not_found","message":"nothing published","requestId":"r1"}"#.utf8)))
        do {
            _ = try await fixture.api.contentManifest(ifNoneMatch: nil)
            XCTFail("expected an error")
        } catch let error as APIError {
            XCTAssertEqual(error, .http(status: 404, body: Contract.ErrorBody(code: "not_found", message: "nothing published", requestId: "r1")))
            XCTAssertFalse(error.isRetryable)
        }
    }
}

// MARK: - Fixture

/// Temporary on-disk store + cache and a mock server publishing packages built from the legacy
/// content.
final class SyncFixture {
    let root: URL
    let store: ContentPackageStore
    let cache: AssetCache
    let server = MockServer()
    let api: APIClient
    let legacy: LearningContent
    let bundled: BundledAssetIndex
    let configuration: AppContentConfiguration
    private(set) var lastManifest: Contract.ContentManifest?

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("sync-\(UUID().uuidString)", isDirectory: true)
        store = ContentPackageStore(root: root.appendingPathComponent("Content"))
        cache = AssetCache(root: root.appendingPathComponent("Assets"))
        api = APIClient(baseURL: URL(string: "http://localhost:8080/v1")!, transport: URLSessionTransport(session: server.session()))
        legacy = try LegacyContentSource().load(bundle: .main)
        bundled = BundledAssetIndex(bundle: .main, content: legacy)
        configuration = try AppContentConfiguration.bundled(.main)
    }

    func service(cacheLimitBytes: Int = 50 * 1024 * 1024) -> ContentSyncService {
        ContentSyncService(api: api, store: store, cache: cache, bundled: bundled, configuration: configuration,
                           retry: .immediate, cacheLimitBytes: cacheLimitBytes)
    }

    func repository() -> LocalContentRepository {
        LocalContentRepository(store: store, bundled: BundledContentRepository(bundle: .main))
    }

    func locator(_ content: LearningContent) -> ContentAssetLocator {
        ContentAssetLocator(content: content, cache: cache, bundle: .main, bundled: bundled)
    }

    @MainActor
    func container() throws -> AppContainer {
        let progress = try SwiftDataProgressRepository(storeURL: nil, legacyProfile: nil)
        let cache = cache, bundled = bundled
        return AppContainer(
            configuration: AppConfiguration(apiBaseURL: api.baseURL),
            content: repository(),
            makeProgress: { progress },
            entitlements: ConfigEntitlementService(),
            makeAssetLocator: { ContentAssetLocator(content: $0, cache: cache, bundle: .main, bundled: bundled) },
            contentSync: service()
        )
    }

    /// Publishes a package on the mock server. Every legacy recording is listed with the hash of
    /// its bundled file unless `assetBytes` replaces it; `servedBytes` lets a test serve bytes
    /// that differ from what the manifest promises.
    func publish(
        version: Int,
        package: Contract.ContentPackage? = nil,
        assetBytes: [UUID: Data] = [:],
        servedBytes: [UUID: Data] = [:],
        packageSha256: String? = nil,
        packageByteSize: Int? = nil,
        minimumClientSchemaVersion: Int = 1
    ) throws {
        var package = package ?? ContentContractTests.contractPackage(from: legacy)
        package.version = version
        let packageData = try JSONEncoder().encode(package)

        var assets: [Contract.ManifestAsset] = []
        var seen = Set<UUID>()
        for word in legacy.words {
            guard let id = word.audioAssetId, seen.insert(id).inserted else { continue }
            let data = try assetBytes[id] ?? Data(contentsOf: XCTUnwrap(bundled.urls[id]))
            let lessonIds = legacy.allLessons.filter { $0.wordIds.contains(word.id) }.map(\.id)
            assets.append(Contract.ManifestAsset(id: id, kind: .audio, byteSize: data.count, sha256: Checksum.sha256Hex(data),
                                                 url: "assets/\(id.uuidString).mp3", lessonIds: lessonIds))
            if let served = servedBytes[id] ?? assetBytes[id] {
                server.on("/v1/assets/\(id.uuidString).mp3", .json(served))
            }
        }
        let manifest = Contract.ContentManifest(
            version: version, schemaVersion: 1, minimumClientSchemaVersion: minimumClientSchemaVersion,
            publishedAt: "2026-12-16T00:00:00Z",
            packageUrl: "http://localhost:8080/v1/content/versions/\(version)",
            packageSha256: packageSha256 ?? Checksum.sha256Hex(packageData),
            packageByteSize: packageByteSize ?? packageData.count,
            assets: assets
        )
        lastManifest = manifest
        server.on("/v1/content/manifest", .json(try JSONEncoder().encode(manifest), headers: ["ETag": "\"v\(version)\""]))
        server.on("/v1/content/versions/\(version)", .json(packageData))
    }

    func manifest() throws -> Contract.ContentManifest {
        try XCTUnwrap(lastManifest)
    }

    func packageDirectories() throws -> [String] {
        guard FileManager.default.fileExists(atPath: store.packagesDirectory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: store.packagesDirectory.path).sorted()
    }
}
