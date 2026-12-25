import Fluent
import Foundation
import SQLKit
import Vapor

/// Contract `Publication`.
struct Publication: Codable, Sendable {
    var version: Int
    var publishedAt: Date
    @ExplicitNull var publishedBy: EntityID?
    var notes: String
    var packageSha256: String
    var manifestSha256: String
    @ExplicitNull var rolledBackFromVersion: Int?
    var isActive: Bool

    /// Over `content_publications p JOIN content_versions v`.
    static let document: SQLQueryString = """
        jsonb_build_object(
            'version', p.version, 'publishedAt', \(unsafeRaw: SQLText.timestamp("p.published_at")), 'publishedBy', p.published_by, 'notes', p.notes,
            'packageSha256', v.package_sha256, 'manifestSha256', v.manifest_sha256, 'rolledBackFromVersion', v.rolled_back_from_version, 'isActive', p.is_active)
        """
}

/// Contract `PublishRequest`.
struct PublishRequest: Codable, Sendable {
    var notes: String
    var expectedDraftRevision: Int?
}

/// Contract `RollbackRequest`.
struct RollbackRequest: Codable, Sendable { var notes: String }

enum PublishOutcome: Sendable {
    case published(Publication)
    case invalid(ValidationReport)
}

/// Turns the draft into an immutable version (master plan §5.4). All or nothing: the package and
/// manifest are uploaded first, under names that contain their hash, and learners see them only when
/// the transaction that makes the version active commits.
struct PublishingService {
    let database: any Database
    let storage: AssetStorage
    let context: ChangeContext

    static func validate(_ database: any Database, actor: Actor) async throws -> ValidationReport {
        try actor.require(.validateContent)
        // The lock gives one consistent view of all tables.
        return try await database.draftTransaction { sql in DraftReview(try await DraftContent.load(sql)).report }
    }

    func publish(_ request: PublishRequest) async throws -> PublishOutcome {
        try context.actor.require(.publish)
        let notes = try Self.validated(request.notes)
        return try await database.draftTransaction { sql in
            let review = DraftReview(try await DraftContent.load(sql))
            if let expected = request.expectedDraftRevision, expected != review.draft.revision {
                throw APIError.conflict("The draft has changed since you checked it. Validate again.", code: "draft_changed")
            }
            guard review.isValid else { return .invalid(review.report) }
            let version = try await Self.nextVersion(sql), publishedAt = Self.now()
            let package = review.package(version: version, publishedAt: publishedAt)
            let source: Source = if case .command = context.actor { .seed } else { .publish }
            return .published(try await activate(
                package, bytes: try CanonicalJSON.encoder.encode(package), source: source, draftRevision: review.draft.revision, review: review, notes: notes, sql
            ))
        }
    }

    /// Publishes an earlier snapshot again under a new version number. The draft stays as it is.
    func rollback(to version: Int, notes: String) async throws -> Publication {
        try context.actor.require(.publish)
        let notes = try Self.validated(notes)
        return try await database.draftTransaction { sql in
            guard let old = try await PublishedVersion.load(version, sql) else { throw APIError.notFound("No such version") }
            let next = try await Self.nextVersion(sql), publishedAt = Self.now()
            // Edited as plain JSON, so fields this server version does not know survive.
            guard var fields = try CanonicalJSON.decoder.decode(JSONValue.self, from: old.packageBytes).objectValue else { throw Abort(.internalServerError) }
            fields["version"] = .integer(next)
            fields["publishedAt"] = try JSONValue.from(publishedAt)
            let bytes = try CanonicalJSON.encoder.encode(JSONValue.object(fields))
            let package = try CanonicalJSON.decoder.decode(ContentPackage.self, from: bytes)
            let review = DraftReview(try await DraftContent.load(sql))
            return try await activate(package, bytes: bytes, source: .rollback(from: version), draftRevision: nil, review: review, notes: notes, sql)
        }
    }

    private enum Source {
        case publish, seed, rollback(from: Int)

        var name: String {
            switch self {
            case .publish: "publish"
            case .seed: "seed"
            case .rollback: "rollback"
            }
        }
        var oldVersion: Int? { if case .rollback(let version) = self { version } else { nil } }
    }

    private func activate(
        _ package: ContentPackage, bytes: Data, source: Source, draftRevision: Int?, review: DraftReview, notes: String, _ sql: any SQLDatabase
    ) async throws -> Publication {
        let version = package.version, packageHash = SHA256Hex.of(bytes)
        let packageKey = "packages/v\(version)/\(packageHash).json"
        let manifest = ContentManifest(
            version: version, publishedAt: package.publishedAt, packageUrl: storage.publicURL(packageKey), packageSha256: packageHash, packageByteSize: bytes.count,
            assets: ContentManifest.assets(of: package, storage: storage)
        )
        let manifestBytes = try CanonicalJSON.encoder.encode(manifest), manifestHash = SHA256Hex.of(manifestBytes)
        let manifestKey = "manifests/v\(version)/\(manifestHash).json"

        try await storage.objects.write(bytes, to: packageKey, contentType: "application/json")
        try await storage.objects.write(manifestBytes, to: manifestKey, contentType: "application/json")

        try await sql.raw("""
            INSERT INTO content_versions (version, schema_version, source, package, package_sha256, package_byte_size, manifest, manifest_sha256,
                package_object_key, manifest_object_key, draft_revision, rolled_back_from_version, created_by)
            VALUES (\(bind: version), \(bind: package.schemaVersion), \(bind: source.name), \(bind: String(decoding: bytes, as: UTF8.self))::jsonb, \(bind: packageHash), \(bind: bytes.count),
                \(bind: String(decoding: manifestBytes, as: UTF8.self))::jsonb, \(bind: manifestHash), \(bind: packageKey), \(bind: manifestKey),
                \(bind: draftRevision), \(bind: source.oldVersion), \(bind: context.actor.userID?.uuid))
            """).run()
        // Loading checks the hashes: the stored snapshot must give back exactly these bytes.
        _ = try await PublishedVersion.load(version, sql)

        try await sql.raw("UPDATE content_publications SET is_active = false, deactivated_at = now() WHERE is_active").run()
        let id = EntityID.random()
        try await sql.raw("""
            INSERT INTO content_publications (id, version, published_by, published_at, notes, is_active, activated_at)
            VALUES (\(bind: id.uuid), \(bind: version), \(bind: context.actor.userID?.uuid), \(bind: package.publishedAt), \(bind: notes), true, now())
            """).run()
        try await updateStatuses(package, review, sql)

        guard let publication = try await Self.history(sql, limit: 1).first else { throw Abort(.internalServerError) }
        try await AuditLog(sql: sql).record(source.oldVersion == nil ? "publication.published" : "publication.rolledBack", .publication, id: id, after: publication, context: context)
        return publication
    }

    /// `published` = learners now get exactly this item's draft content.
    private func updateStatuses(_ package: ContentPackage, _ review: DraftReview, _ sql: any SQLDatabase) async throws {
        try await sql.raw("\(unsafeRaw: M012_PublishingStatus.beginStatusUpdate)").run()
        func update<Item: Encodable>(_ table: String, _ draft: [Item], _ published: [Item], _ id: (Item) -> EntityID) async throws {
            func content(_ item: Item) throws -> [String: JSONValue] {
                (try JSONValue.from(item).objectValue ?? [:]).filter { !["status", "revision", "updatedAt"].contains($0.key) }
            }
            let live = Dictionary(uniqueKeysWithValues: try published.map { (id($0), try content($0)) })
            let same = try draft.filter { try live[id($0)] == content($0) }.map(id)
            try await sql.raw("""
                UPDATE \(unsafeRaw: table) t SET status = n.status
                FROM (SELECT id, CASE WHEN id IN (SELECT value::uuid FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(same))::jsonb)) THEN 'published' ELSE 'draft' END AS status
                      FROM \(unsafeRaw: table)) n
                WHERE t.id = n.id AND t.status <> 'archived' AND t.status <> n.status
                """).run()
        }
        try await update("words", review.words, package.words, \.id)
        try await update("categories", review.categories, package.categories, \.id)
        try await update("lessons", review.lessons, package.lessons, \.id)
        try await update("learning_paths", review.paths, package.learningPaths, \.id)
        try await update("reward_configurations", review.draft.rewards, package.rewardConfigurations, \.id)
    }

    /// Newest first.
    static func history(_ sql: any SQLDatabase, limit: Int? = nil) async throws -> [Publication] {
        try await sql.documents(Publication.self, """
            SELECT (\(Publication.document))::text AS doc FROM content_publications p JOIN content_versions v ON v.version = p.version
            ORDER BY p.version DESC LIMIT \(bind: limit)
            """)
    }

    private static func nextVersion(_ sql: any SQLDatabase) async throws -> Int {
        try await sql.integer("SELECT coalesce(max(version), 0) + 1 AS value FROM content_versions")
    }

    /// Whole seconds, because that is what the package's timestamp can express.
    private static func now() -> Date { Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)) }

    private static func validated(_ notes: String) throws -> String {
        var validator = Validator()
        let notes = validator.text(notes, "notes", max: 2000)
        try validator.throwIfInvalid()
        return notes
    }
}

struct PublishingController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let content = routes.grouped("content")
        content.requiring(.validateContent).post("validate") { request async throws in
            try Response.json(try await PublishingService.validate(request.db, actor: .user(request.admin)))
        }
        content.requiring(.readContent).get("publications") { request async throws in
            try Response.json(try await PublishingService.history(request.db.sql))
        }

        @Sendable func service(_ request: Request) throws -> PublishingService {
            PublishingService(database: request.db, storage: try request.application.assetStorage, context: try request.changeContext)
        }
        let publish = content.requiring(.publish)
        publish.post("publish") { request async throws in
            switch try await service(request).publish(request.jsonBody(PublishRequest.self)) {
            case .published(let publication): return try Response.json(publication, status: .created)
            case .invalid(let report): return try Response.json(report, status: .unprocessableEntity)
            }
        }
        publish.post("publications", ":version", "rollback") { request async throws in
            guard let version = request.parameters.get("version", as: Int.self), version > 0, version <= Int(Int32.max) else { throw APIError.notFound("No such version") }
            return try Response.json(try await service(request).rollback(to: version, notes: request.jsonBody(RollbackRequest.self).notes), status: .created)
        }
    }
}
