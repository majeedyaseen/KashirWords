import Foundation
import Vapor

/// Where asset bytes, packages and manifests live. Implementations: `S3ObjectStorage` (every real
/// environment) and `LocalStorageMock` (opt-in, development and tests only).
///
/// Key prefixes: `uploads/` holds unverified uploads and must stay private; `assets/`, `packages/`
/// and `manifests/` hold verified, immutable objects that learners download.
protocol ObjectStorage: Sendable {
    /// A URL that allows one PUT of `key` with exactly `headers` until it expires.
    func presignUpload(_ key: String, headers: [String: String], expiresIn seconds: Int) async throws -> String
    /// nil when the object does not exist.
    func byteSize(of key: String) async throws -> Int?
    func read(_ key: String) async throws -> Data?
    func write(_ data: Data, to key: String, contentType: String) async throws
    func delete(_ key: String) async throws
    /// Throws when the bucket cannot be reached with the configured credentials.
    func checkAvailable() async throws
    func shutdown() async throws
}

/// Storage could not be reached or refused the request → 503 `unavailable`.
struct StorageUnavailable: Error {
    var underlying: any Error
}

/// Storage plus the public base URL its published objects are served from (CDN or bucket).
struct AssetStorage: Sendable {
    var objects: any ObjectStorage
    var publicBaseURL: String

    func publicURL(_ key: String) -> String { "\(publicBaseURL)/\(key)" }
}

struct StorageReadinessCheck: ReadinessCheck {
    let name = "objectStorage"

    func check(_ request: Request) async throws {
        try await request.application.assetStorage.objects.checkAvailable()
    }
}

extension Application {
    private struct AssetStorageKey: StorageKey { typealias Value = AssetStorage }

    /// Throws 503 when no storage is configured.
    var assetStorage: AssetStorage {
        get throws {
            guard let value = storage[AssetStorageKey.self] else {
                throw APIError(status: .serviceUnavailable, code: "unavailable", reason: "File storage is not configured")
            }
            return value
        }
    }

    func useAssetStorage(_ value: AssetStorage) { storage[AssetStorageKey.self] = value }

    var hasAssetStorage: Bool { storage[AssetStorageKey.self] != nil }
}

/// Closes the storage client when the application stops.
struct StorageLifecycle: LifecycleHandler {
    func shutdownAsync(_ application: Application) async {
        guard application.hasAssetStorage else { return }
        do {
            try await application.assetStorage.objects.shutdown()
        } catch {
            application.logger.warning("Closing the storage client failed", metadata: ["error": "\(error)"])
        }
    }
}
