import Crypto
import Foundation
import NIOConcurrencyHelpers
import SQLKit
import Vapor

enum SHA256Hex {
    static func of(_ data: Data) -> String { SHA256.hash(data: data).hexString }
}

/// One immutable published version, with the exact bytes its hashes were computed from.
struct PublishedVersion: Sendable {
    var version: Int
    var packageBytes: Data
    var packageSha256: String
    var manifestBytes: Data
    var manifestSha256: String
    var package: ContentPackage

    /// nil when the version does not exist. PostgreSQL reorders JSON keys, so the bytes are rebuilt
    /// in canonical form and compared with the stored hashes: damaged content is never served.
    static func load(_ version: Int, _ sql: any SQLDatabase) async throws -> PublishedVersion? {
        guard let row = try await sql.raw("""
            SELECT package::text AS package, package_sha256::text AS package_sha256, manifest::text AS manifest, manifest_sha256::text AS manifest_sha256
            FROM content_versions WHERE version = \(bind: version)
            """).first() else { return nil }
        func bytes(_ column: String) throws -> (Data, String) {
            let value = try CanonicalJSON.decoder.decode(JSONValue.self, from: Data(row.decode(column: column, as: String.self).utf8))
            let data = try CanonicalJSON.encoder.encode(value), hash = try row.decode(column: "\(column)_sha256", as: String.self)
            guard SHA256Hex.of(data) == hash else { throw PublishedContentDamaged(version: version, part: column) }
            return (data, hash)
        }
        let (package, packageHash) = try bytes("package"), (manifest, manifestHash) = try bytes("manifest")
        return PublishedVersion(
            version: version, packageBytes: package, packageSha256: packageHash, manifestBytes: manifest, manifestSha256: manifestHash,
            package: try CanonicalJSON.decoder.decode(ContentPackage.self, from: package)
        )
    }
}

struct PublishedContentDamaged: Error { var version: Int; var part: String }

/// Keeps recently used versions in memory. Versions never change, so entries never go stale; which
/// one is active is read from the database every time.
final class PublishedContentCache: Sendable {
    private static let capacity = 4
    private let versions = NIOLockedValueBox<[PublishedVersion]>([])

    func version(_ number: Int, _ sql: any SQLDatabase) async throws -> PublishedVersion? {
        if let cached = versions.withLockedValue({ $0.first { $0.version == number } }) { return cached }
        guard let loaded = try await PublishedVersion.load(number, sql) else { return nil }
        versions.withLockedValue { list in
            list.removeAll { $0.version == number }
            list.insert(loaded, at: 0)
            if list.count > Self.capacity { list.removeLast() }
        }
        return loaded
    }

    func active(_ sql: any SQLDatabase) async throws -> PublishedVersion {
        let number = try await sql.integer("SELECT version AS value FROM content_publications WHERE is_active")
        guard number > 0, let version = try await version(number, sql) else { throw APIError.notFound("No content has been published yet") }
        return version
    }
}

extension Application {
    private struct PublishedContentKey: StorageKey { typealias Value = PublishedContentCache }

    var publishedContent: PublishedContentCache {
        guard let cache = storage[PublishedContentKey.self] else { fatalError("PublishedContentCache used before configure(_:) ran") }
        return cache
    }

    func usePublishedContent() { storage[PublishedContentKey.self] = PublishedContentCache() }
}

extension Request {
    var activeContent: PublishedVersion {
        get async throws { try await application.publishedContent.active(db.sql) }
    }

    /// A public response with `ETag` = SHA-256 of the body, or 304 when the client already has it.
    func publicJSON(_ data: Data, sha256: String? = nil, cacheControl: String = "public, no-cache") -> Response {
        let etag = "\"\(sha256 ?? SHA256Hex.of(data))\""
        let known = headers[canonicalForm: "If-None-Match"].map { $0.hasPrefix("W/") ? String($0.dropFirst(2)) : String($0) }
        var responseHeaders = HTTPHeaders()
        responseHeaders.add(name: .eTag, value: etag)
        responseHeaders.add(name: .cacheControl, value: cacheControl)
        guard !known.contains(etag), !known.contains("*") else { return Response(status: .notModified, headers: responseHeaders) }
        responseHeaders.contentType = .json
        return Response(headers: responseHeaders, body: .init(data: data))
    }

    func publicJSON(_ value: some Encodable) throws -> Response { publicJSON(try CanonicalJSON.encoder.encode(value)) }
}

/// Position in the word list of one version. Naming the version keeps paging consistent when a new
/// version is published halfway.
private struct LexiconCursor {
    var v: Int
    var o: Int

    var encoded: String { "\(v).\(o)" }

    init(v: Int, o: Int) { self.v = v; self.o = o }

    init(decoding raw: String) throws {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 2, let v = parts[0], let o = parts[1], (1...Int(Int32.max)).contains(v), o >= 0 else { throw APIError.badRequest("The cursor is invalid") }
        self.init(v: v, o: o)
    }
}

/// `/content/*` and `/config/*`: public, always from the active published version.
struct PublishedContentController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let content = routes.grouped("content")
        content.get("manifest") { request async throws in
            let active = try await request.activeContent
            return request.publicJSON(active.manifestBytes, sha256: active.manifestSha256)
        }
        content.get("versions", ":version") { request async throws in
            guard let number = request.parameters.get("version", as: Int.self), (1...Int(Int32.max)).contains(number),
                  let version = try await request.application.publishedContent.version(number, request.db.sql)
            else { throw APIError.notFound("No such version") }
            return request.publicJSON(version.packageBytes, sha256: version.packageSha256, cacheControl: "public, max-age=31536000, immutable")
        }
        content.get("lexicon") { request async throws in
            var limit = 50
            if let raw = try request.queryValue("limit") {
                guard let value = Int(raw), (1...200).contains(value) else { throw APIError.badRequest("limit must be between 1 and 200") }
                limit = value
            }
            let cursor = try request.queryValue("cursor").map(LexiconCursor.init(decoding:))
            let version: PublishedVersion
            if let cursor {
                guard let named = try await request.application.publishedContent.version(cursor.v, request.db.sql) else { throw APIError.badRequest("The cursor is invalid") }
                version = named
            } else {
                version = try await request.activeContent
            }
            let words = version.package.words, start = min(cursor?.o ?? 0, words.count), end = min(start + limit, words.count)
            return try request.publicJSON(Page(items: Array(words[start..<end]), nextCursor: end < words.count ? LexiconCursor(v: version.version, o: end).encoded : nil))
        }
        content.get("categories") { request async throws in try request.publicJSON(try await request.activeContent.package.categories) }
        content.get("learning-paths") { request async throws in try request.publicJSON(try await request.activeContent.package.learningPaths) }
        content.get("lessons", ":id") { request async throws in
            let id = try request.entityID()
            guard let lesson = try await request.activeContent.package.lessons.first(where: { $0.id == id }) else { throw APIError.notFound() }
            return try request.publicJSON(lesson)
        }

        let config = routes.grouped("config")
        config.get("features") { request async throws in try request.publicJSON(try await request.activeContent.package.features) }
        config.get("rewards") { request async throws in
            guard let reward = try await request.activeContent.package.rewardConfigurations.first else { throw APIError.notFound() }
            return try request.publicJSON(reward)
        }
        config.get("entitlements") { request async throws in try request.publicJSON(try await request.activeContent.package.entitlements) }
    }
}
