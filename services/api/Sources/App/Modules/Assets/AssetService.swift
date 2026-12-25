import Crypto
import Fluent
import SQLKit
import Vapor

struct AssetRepository {
    let sql: any SQLDatabase
    /// nil leaves `deliveryUrl` empty.
    var publicBaseURL: String?

    private var document: SQLQueryString {
        """
        jsonb_build_object(
            'id', id, 'kind', kind, 'mimeType', mime_type, 'byteSize', byte_size, 'sha256', sha256, 'version', version, 'replacesAssetId', replaces_asset_id,
            'originalFilename', original_filename, 'durationMs', duration_ms, 'width', width, 'height', height, 'altText', alt_text, 'status', status,
            'deliveryUrl', CASE WHEN status = 'ready' THEN \(bind: publicBaseURL)::text || '/' || object_key END,
            'failureReasons', to_jsonb(failure_reasons), 'createdAt', \(unsafeRaw: SQLText.timestamp("created_at")))
        """
    }

    func find(_ id: EntityID, forUpdate: Bool = false) async throws -> Asset? {
        try await sql.documents(Asset.self, "SELECT (\(document))::text AS doc FROM assets WHERE id = \(bind: id.uuid) \(unsafeRaw: forUpdate ? "FOR UPDATE" : "")").first
    }

    func all() async throws -> [Asset] {
        try await sql.documents(Asset.self, "SELECT (\(document))::text AS doc FROM assets ORDER BY created_at, id")
    }

    func page(kind: AssetKind?, status: AssetStatus?, _ page: PageRequest) async throws -> Page<Asset> {
        var conditions: SQLQueryString = "TRUE"
        if let kind { conditions += " AND kind = \(bind: kind.rawValue)" }
        if let status { conditions += " AND status = \(bind: status.rawValue)" }
        return try await sql.page(Asset.self, page, orderedBy: "created_at", from: "assets", where: conditions, document: document)
    }

    func insert(_ asset: Asset, userID: EntityID?) async throws {
        try await sql.raw("""
            INSERT INTO assets (id, kind, mime_type, byte_size, sha256, object_key, version, replaces_asset_id, original_filename, alt_text, uploaded_by)
            VALUES (\(bind: asset.id.uuid), \(bind: asset.kind.rawValue), \(bind: asset.mimeType.rawValue), \(bind: asset.byteSize), \(bind: asset.sha256), \(bind: asset.objectKey),
                    \(bind: asset.version), \(bind: asset.replacesAssetId?.uuid), \(bind: asset.originalFilename), \(bind: asset.altText), \(bind: userID?.uuid))
            """).run()
    }

    func markReady(_ id: EntityID, _ info: MediaInspector.Info) async throws {
        try await sql.raw("""
            UPDATE assets SET status = 'ready', verified_at = now(), failure_reasons = '{}', duration_ms = \(bind: info.durationMs), width = \(bind: info.width), height = \(bind: info.height)
            WHERE id = \(bind: id.uuid)
            """).run()
    }

    func markFailed(_ id: EntityID, _ reasons: [AssetVerification.Failure]) async throws {
        try await sql.raw("""
            UPDATE assets SET status = 'failed', failure_reasons = ARRAY(SELECT jsonb_array_elements_text(\(bind: try CanonicalJSON.string(reasons))::jsonb)) WHERE id = \(bind: id.uuid)
            """).run()
    }
}

/// Compares uploaded bytes with what was declared.
enum AssetVerification {
    enum Failure: String, Codable, Sendable {
        case object_missing, size_mismatch, checksum_mismatch, mime_mismatch, unreadable_audio, unreadable_image, dimensions_too_large
    }

    enum Outcome: Sendable {
        case verified(MediaInspector.Info)
        case failed([Failure])
    }

    static func verify(_ data: Data, byteSize: Int, sha256: String, type: AssetPolicy.MIMEType) -> Outcome {
        guard data.count == byteSize else { return .failed([.size_mismatch]) }
        var failures: [Failure] = []
        if SHA256.hash(data: data).hexString != sha256 { failures.append(.checksum_mismatch) }
        guard MediaInspector.detectType(data) == type.rawValue else { return .failed(failures + [.mime_mismatch]) }
        guard let info = MediaInspector.inspect(data, type: type.rawValue) else {
            return .failed(failures + [type.kind == .audio ? .unreadable_audio : .unreadable_image])
        }
        if max(info.width ?? 0, info.height ?? 0) > AssetPolicy.maximumSide { failures.append(.dimensions_too_large) }
        return failures.isEmpty ? .verified(info) : .failed(failures)
    }
}

struct AssetService {
    let database: any Database
    let storage: AssetStorage
    let context: ChangeContext

    func createUploadIntent(_ input: UploadIntentRequest) async throws -> UploadIntent {
        try context.actor.require(.manageAssets)
        let asset = try await database.transaction { database in
            let sql = database.sql
            var validator = Validator()
            if input.mimeType.kind != input.kind { validator.fail("mimeType", "invalid_value", "Does not match kind \(input.kind.rawValue)") }
            validator.range(input.byteSize, "byteSize", 1...AssetPolicy.maximumByteSize)
            if input.sha256.wholeMatch(of: /[a-f0-9]{64}/) == nil { validator.fail("sha256", "invalid_value", "Must be a SHA-256 in lowercase hexadecimal") }
            let filename = validator.optionalText(input.originalFilename, "originalFilename", max: 255)
            let altText = validator.optionalText(input.altText, "altText", max: 500)
            var version = 1
            if let id = input.replacesAssetId {
                if let replaced = try await AssetRepository(sql: sql).find(id) {
                    version = replaced.version + 1
                    if replaced.kind != input.kind { validator.fail("replacesAssetId", "invalid_value", "Replaces an asset of another kind") }
                } else {
                    validator.fail("replacesAssetId", "broken_reference", "No such asset: \(id)")
                }
            }
            try validator.throwIfInvalid()

            let asset = Asset(
                id: .random(), kind: input.kind, mimeType: input.mimeType, byteSize: input.byteSize, sha256: input.sha256, version: version,
                replacesAssetId: input.replacesAssetId, originalFilename: filename, altText: altText, status: .pendingUpload, failureReasons: [], createdAt: Date()
            )
            try await AssetRepository(sql: sql).insert(asset, userID: context.actor.userID)
            let stored = try await require(asset.id, sql)
            try await AuditLog(sql: sql).record("asset.created", .asset, id: asset.id, after: stored, context: context)
            return stored
        }
        // The checksum header lets storage itself refuse other bytes; `complete` checks again.
        let headers = ["Content-Type": asset.mimeType.rawValue, "x-amz-checksum-sha256": Self.base64(hex: asset.sha256)]
        let expiresAt = Date().addingTimeInterval(TimeInterval(AssetPolicy.uploadTTL))
        let url = try await storage.objects.presignUpload(asset.uploadKey, headers: headers, expiresIn: AssetPolicy.uploadTTL)
        return UploadIntent(asset: asset, uploadUrl: url, uploadHeaders: headers, expiresAt: expiresAt)
    }

    /// Verifies the uploaded bytes and copies them to their permanent key. The copy matters: the
    /// upload URL stays valid for a while, and must not be able to change a verified file.
    func complete(_ id: EntityID) async throws -> Asset {
        try context.actor.require(.manageAssets)
        let (asset, finished) = try await database.transaction { database in
            let sql = database.sql
            let repository = AssetRepository(sql: sql, publicBaseURL: storage.publicBaseURL)
            guard let before = try await repository.find(id, forUpdate: true) else { throw APIError.notFound() }
            switch before.status {
            case .ready: return (before, false) // a retry of a request that already succeeded
            case .failed, .archived: throw APIError.conflict("This upload is \(before.status.rawValue). Start a new upload.")
            case .pendingUpload, .processing: break
            }

            switch try await verify(before) {
            case .failed(let reasons):
                try await repository.markFailed(id, reasons)
            case .verified(let info):
                try await repository.markReady(id, info)
            }
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record(after.status == .ready ? "asset.verified" : "asset.failed", .asset, id: id, before: before, after: after, context: context)
            return (after, true)
        }
        // Only after the result is stored. A leftover is harmless: `uploads/` is private.
        if finished { try? await storage.objects.delete(asset.uploadKey) }
        return asset
    }

    /// Closes uploads that were started but never completed, so they do not count as pending for ever.
    func closeAbandoned(olderThanHours hours: Int) async throws -> Int {
        try context.actor.require(.manageAssets)
        let closed = try await database.transaction { database in
            let sql = database.sql, repository = AssetRepository(sql: sql, publicBaseURL: storage.publicBaseURL)
            let ids = try await sql.raw("""
                SELECT id FROM assets WHERE status = 'pendingUpload' AND created_at < now() - make_interval(hours => \(bind: hours)::int) ORDER BY id FOR UPDATE SKIP LOCKED
                """).all().map { EntityID(try $0.decode(column: "id", as: UUID.self)) }
            var closed: [Asset] = []
            for id in ids {
                let before = try await require(id, sql)
                try await repository.markFailed(id, [.object_missing])
                let after = try await require(id, sql)
                try await AuditLog(sql: sql).record("asset.failed", .asset, id: id, before: before, after: after, context: context)
                closed.append(after)
            }
            return closed
        }
        for asset in closed { try? await storage.objects.delete(asset.uploadKey) }
        return closed.count
    }

    private func verify(_ asset: Asset) async throws -> AssetVerification.Outcome {
        guard let size = try await storage.objects.byteSize(of: asset.uploadKey) else { return .failed([.object_missing]) }
        // Checked before downloading, so an oversized upload is never read into memory.
        guard size == asset.byteSize else { return .failed([.size_mismatch]) }
        guard let data = try await storage.objects.read(asset.uploadKey) else { return .failed([.object_missing]) }
        let outcome = AssetVerification.verify(data, byteSize: asset.byteSize, sha256: asset.sha256, type: asset.mimeType)
        if case .verified = outcome {
            try await storage.objects.write(data, to: asset.objectKey, contentType: asset.mimeType.rawValue)
        }
        return outcome
    }

    func updateAltText(_ id: EntityID, _ update: AssetUpdate) async throws -> Asset {
        try context.actor.require(.manageAssets)
        return try await database.draftTransaction { sql in
            let before = try await require(id, sql)
            var validator = Validator()
            let altText = validator.optionalText(update.altText, "altText", max: 500)
            try validator.throwIfInvalid()
            guard altText != before.altText else { return before }
            try await sql.raw("UPDATE assets SET alt_text = \(bind: altText) WHERE id = \(bind: id.uuid)").run()
            // Alt text is part of the published package, so this is a change to the draft.
            try await sql.raw("UPDATE content_draft_state SET revision = revision + 1, updated_at = now() WHERE id = 1").run()
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("asset.updated", .asset, id: id, before: before, after: after, context: context)
            return after
        }
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> Asset {
        guard let asset = try await AssetRepository(sql: sql, publicBaseURL: storage.publicBaseURL).find(id) else { throw APIError.notFound() }
        return asset
    }

    static func base64(hex: String) -> String {
        let digits = Array(hex)
        return Data(stride(from: 0, to: digits.count - 1, by: 2).compactMap { UInt8(String(digits[$0...$0 + 1]), radix: 16) }).base64EncodedString()
    }
}

struct AssetController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        @Sendable func service(_ request: Request) throws -> AssetService {
            AssetService(database: request.db, storage: try request.application.assetStorage, context: try request.changeContext)
        }
        @Sendable func repository(_ request: Request) -> AssetRepository {
            AssetRepository(sql: request.db.sql, publicBaseURL: try? request.application.assetStorage.publicBaseURL)
        }

        let read = routes.requiring(.readContent).grouped("assets")
        read.get { request async throws in
            let kind = try request.queryEnum("kind", AssetKind.self), status = try request.queryEnum("status", AssetStatus.self)
            return try Response.json(try await repository(request).page(kind: kind, status: status, PageRequest(request)))
        }
        read.get(":id") { request async throws in
            guard let asset = try await repository(request).find(request.entityID()) else { throw APIError.notFound() }
            return try Response.json(asset)
        }

        let manage = routes.requiring(.manageAssets).grouped("assets")
        manage.post("upload-intents") { request async throws in
            try Response.json(try await service(request).createUploadIntent(request.jsonBody(UploadIntentRequest.self)), status: .created)
        }
        manage.post(":id", "complete") { request async throws in
            try Response.json(try await service(request).complete(request.entityID()))
        }
        manage.patch(":id") { request async throws in
            try Response.json(try await service(request).updateAltText(request.entityID(), request.jsonBody(AssetUpdate.self)))
        }
    }
}
