import SQLKit
import Vapor

/// `App cleanup`: removes sessions that can no longer be used and closes abandoned uploads. Run daily.
struct CleanupCommand: AsyncCommand {
    struct Signature: CommandSignature { init() {} }

    let help = "Removes expired sessions and abandoned uploads"

    func run(using context: CommandContext, signature: Signature) async throws {
        let app = context.application
        let result = try await Maintenance(app: app).cleanUp()
        context.console.info("sessions: \(result.tokens) old tokens removed")
        context.console.info("uploads: \(result.uploads) abandoned uploads closed")
    }
}

/// `App verify-content`: proves that every published version and every file is present and undamaged.
/// Run after a restore.
struct VerifyContentCommand: AsyncCommand {
    struct Signature: CommandSignature { init() {} }

    let help = "Checks all published versions and stored files against their SHA-256"

    func run(using context: CommandContext, signature: Signature) async throws {
        let result = try await Maintenance(app: context.application).verifyContent()
        context.console.info("versions: \(result.versions) checked; files: \(result.files) checked")
        guard result.problems.isEmpty else { throw CommandFailure("\(result.problems.count) problems:\n  " + result.problems.joined(separator: "\n  ")) }
        context.console.info("no problems found")
    }
}

struct Maintenance {
    let app: Application

    /// Uploads are abandoned after a day; the upload URL is valid for 15 minutes.
    static let abandonedAfterHours = 24
    /// Used tokens are kept for a while because presenting one reveals a stolen session. One whose
    /// replacement was never used stays until it expires: an app that lost the answer still needs it,
    /// however long it was away.
    static let usedTokenDays = 30

    func cleanUp() async throws -> (tokens: Int, uploads: Int) {
        let sql = app.db.sql
        let tokens = try await sql.integer("""
            WITH removed AS (
                DELETE FROM refresh_tokens t WHERE expires_at < now() OR (
                    revoked_at < now() - make_interval(days => \(bind: Self.usedTokenDays)::int)
                    AND NOT EXISTS (SELECT FROM refresh_tokens r WHERE r.id = t.replaced_by_id AND r.revoked_at IS NULL)
                ) RETURNING 1
            )
            SELECT count(*) AS value FROM removed
            """)
        guard app.hasAssetStorage else { return (tokens, 0) }
        let service = AssetService(database: app.db, storage: try app.assetStorage, context: ChangeContext(actor: .command))
        return (tokens, try await service.closeAbandoned(olderThanHours: Self.abandonedAfterHours))
    }

    func verifyContent() async throws -> (versions: Int, files: Int, problems: [String]) {
        let sql = app.db.sql, objects = try app.assetStorage.objects
        var files: [(key: String, sha256: String)] = [], problems: [String] = []
        let versions = try await sql.raw("SELECT version, package_object_key, package_sha256::text AS package_sha256, manifest_object_key, manifest_sha256::text AS manifest_sha256 FROM content_versions ORDER BY version").all()
        for row in versions {
            let number = try row.decode(column: "version", as: Int.self)
            for part in ["package", "manifest"] {
                files.append((try row.decode(column: "\(part)_object_key", as: String.self), try row.decode(column: "\(part)_sha256", as: String.self)))
            }
            do { _ = try await PublishedVersion.load(number, sql) } catch { problems.append("version \(number) in the database is damaged: \(error)") }
        }
        for row in try await sql.raw("SELECT object_key, sha256::text AS sha256 FROM assets WHERE status = 'ready' ORDER BY object_key").all() {
            files.append((try row.decode(column: "object_key", as: String.self), try row.decode(column: "sha256", as: String.self)))
        }
        for file in files {
            // An unreachable storage stops the check: it says nothing about the files.
            guard let data = try await objects.read(file.key) else { problems.append("\(file.key) is missing"); continue }
            if SHA256Hex.of(data) != file.sha256 { problems.append("\(file.key) is damaged") }
        }
        return (versions.count, files.count, problems)
    }
}
