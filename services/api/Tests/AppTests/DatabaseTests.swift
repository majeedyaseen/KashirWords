@testable import App
import Fluent
import Foundation
import SQLKit
import Testing
import Vapor
import VaporTesting

/// PostgreSQL tests. They run only when TEST_DATABASE_URL points at a disposable database whose
/// name ends in `_test` (e.g. kashir_words_test in the Docker stack), and are skipped otherwise —
/// never faked. All database suites are nested here so they run one at a time.
@Suite(
    "PostgreSQL",
    .serialized,
    .enabled(if: DatabaseTestSupport.url != nil, "TEST_DATABASE_URL not set")
)
struct DatabaseTests {}

enum DatabaseTestSupport {
    static let url = ProcessInfo.processInfo.environment["TEST_DATABASE_URL"]

    /// Runs `body` against an application connected to the test database, after wiping the
    /// `public` schema. With `migrate`, all migrations are applied first.
    static func withDatabase(
        migrate: Bool,
        config: AppConfig? = nil,
        _ body: (Application, any SQLDatabase) async throws -> Void
    ) async throws {
        let url = try #require(url)
        let databaseName = try #require(URL(string: url)?.path.split(separator: "/").last.map(String.init))
        try #require(databaseName.hasSuffix("_test"), "Refusing to wipe a database whose name does not end in _test")

        try await withTestApp(config: config ?? .test(databaseURL: url, timeout: 5)) { app in
            let sql = try #require(app.db as? any SQLDatabase)
            try await sql.raw("DROP SCHEMA public CASCADE").run()
            try await sql.raw("CREATE SCHEMA public").run()
            if migrate {
                try await app.autoMigrate()
            }
            try await body(app, sql)
        }
    }

    static func tables(_ sql: any SQLDatabase) async throws -> Set<String> {
        let rows = try await sql.raw("SELECT tablename FROM pg_tables WHERE schemaname = 'public'").all()
        return Set(try rows.map { try $0.decode(column: "tablename", as: String.self) })
    }

    static func functions(_ sql: any SQLDatabase) async throws -> Set<String> {
        let rows = try await sql.raw("""
            SELECT p.proname FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.proname LIKE 'kw\\_%'
            """).all()
        return Set(try rows.map { try $0.decode(column: "proname", as: String.self) })
    }

    static func count(_ sql: any SQLDatabase, _ query: String) async throws -> Int {
        let row = try #require(try await sql.raw("\(unsafeRaw: query)").first())
        return try row.decode(column: "count", as: Int.self)
    }

    /// Runs statements in one explicit transaction (one connection; COMMIT errors surface).
    static func inTransaction(_ app: Application, _ statements: [String]) async throws {
        try await app.db.transaction { db in
            let sql = db as! any SQLDatabase
            for statement in statements {
                try await sql.raw("\(unsafeRaw: statement)").run()
            }
        }
    }

    /// Expects a transaction to fail (at a statement or at COMMIT) with SQLSTATE `code`.
    static func expectTransactionFailure(_ app: Application, sqlState code: String, _ statements: [String], sourceLocation: SourceLocation = #_sourceLocation) async {
        do {
            try await inTransaction(app, statements)
            Issue.record("Expected SQLSTATE \(code), transaction committed", sourceLocation: sourceLocation)
        } catch {
            let reflected = String(reflecting: error)
            #expect(reflected.contains(code), "Expected SQLSTATE \(code), got: \(reflected)", sourceLocation: sourceLocation)
        }
    }

    /// Expects `statement` to fail with a PostgreSQL error whose SQLSTATE is `code`.
    static func expectFailure(_ sql: any SQLDatabase, sqlState code: String, _ statement: String, sourceLocation: SourceLocation = #_sourceLocation) async {
        do {
            try await sql.raw("\(unsafeRaw: statement)").run()
            Issue.record("Expected SQLSTATE \(code), statement succeeded: \(statement)", sourceLocation: sourceLocation)
        } catch {
            let reflected = String(reflecting: error)
            #expect(reflected.contains(code), "Expected SQLSTATE \(code), got: \(reflected)", sourceLocation: sourceLocation)
        }
    }
}

/// Every table the B1 migrations create (docs/DATA_MODEL.md).
let expectedTables: Set<String> = [
    "_fluent_migrations", "content_draft_state",
    "users", "roles", "user_roles", "installations", "refresh_tokens",
    "assets",
    "categories", "words", "word_written_forms", "word_translations", "word_category_assignments", "word_image_assets",
    "reward_configurations",
    "learning_paths", "learning_path_units", "lessons", "lesson_words", "exercise_configurations", "exercises", "lesson_asset_assignments",
    "feature_configurations", "entitlement_configurations", "entitlement_products",
    "content_versions", "content_publications",
    "achievements",
    "progress_events", "installation_progress", "lesson_progress", "installation_achievements",
    "audit_logs",
]

extension DatabaseTests {
    @Suite("Migrations")
    struct MigrationTests {
        @Test("Readiness reports the real database as up")
        func readyAgainstPostgres() async throws {
            try await DatabaseTestSupport.withDatabase(migrate: false) { app, _ in
                app.readinessChecks = [DatabaseReadinessCheck()]
                try await app.testing().test(.GET, "v1/health/ready") { res async throws in
                    #expect(res.status == .ok)
                    let body = try res.content.decode(ReadyResponse.self)
                    #expect(body.checks.first?.status == .up)
                }
            }
        }

        @Test("Up on an empty database creates exactly the documented tables")
        func upCreatesTables() async throws {
            try await DatabaseTestSupport.withDatabase(migrate: true) { _, sql in
                do { let actual = try await DatabaseTestSupport.tables(sql); #expect(actual == expectedTables) }
                do { let actual = try await DatabaseTestSupport.functions(sql); #expect(actual == ["kw_set_updated_at", "kw_forbid_mutation", "kw_bump_draft_revision"]) }
                do { let actual = try await DatabaseTestSupport.count(sql, "SELECT count(*) FROM roles"); #expect(actual == 3) }
                do { let actual = try await DatabaseTestSupport.count(sql, "SELECT count(*) FROM content_draft_state"); #expect(actual == 1) }
                do { let actual = try await DatabaseTestSupport.count(sql, "SELECT count(*) FROM _fluent_migrations"); #expect(actual == AppMigrations.all.count) }
            }
        }

        @Test("Down removes everything; up again succeeds (up → down → up)")
        func downThenUpAgain() async throws {
            try await DatabaseTestSupport.withDatabase(migrate: true) { app, sql in
                try await app.autoRevert()
                do { let actual = try await DatabaseTestSupport.tables(sql); #expect(actual == ["_fluent_migrations"]) }
                do { let actual = try await DatabaseTestSupport.functions(sql); #expect(actual.isEmpty) }
                do { let actual = try await DatabaseTestSupport.count(sql, "SELECT count(*) FROM _fluent_migrations"); #expect(actual == 0) }
                let extensions = try await DatabaseTestSupport.count(sql, "SELECT count(*) FROM pg_extension WHERE extname = 'pg_trgm'")
                #expect(extensions == 0)

                try await app.autoMigrate()
                do { let actual = try await DatabaseTestSupport.tables(sql); #expect(actual == expectedTables) }
            }
        }

        @Test("Every migration reverts on its own, in reverse order")
        func stepwiseRevert() async throws {
            try await DatabaseTestSupport.withDatabase(migrate: true) { app, sql in
                // Fluent reverts the last batch; autoMigrate ran all migrations as one batch, so
                // revert each migration directly in reverse order to prove each `down` is complete.
                var remaining = expectedTables
                for migration in AppMigrations.all.reversed() {
                    try await migration.revert(on: app.db)
                    let tables = try await DatabaseTestSupport.tables(sql)
                    #expect(tables.isSubset(of: remaining), "\(migration.name) left unexpected tables")
                    remaining = tables
                }
                do { let actual = try await DatabaseTestSupport.tables(sql); #expect(actual == ["_fluent_migrations"]) }
            }
        }
    }
}
