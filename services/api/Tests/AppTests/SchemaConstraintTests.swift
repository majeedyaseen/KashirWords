@testable import App
import Foundation
import SQLKit
import Testing

// SQLSTATE codes: 23505 unique_violation, 23503 foreign_key_violation, 23514 check_violation,
// 23001 restrict_violation (raised by kw_forbid_mutation).

extension DatabaseTests {
    @Suite("Schema constraints")
    struct SchemaConstraintTests {
        typealias DB = DatabaseTestSupport

        static let user = "11111111-1111-4111-8111-111111111111"
        static let installation = "22222222-2222-4222-8222-222222222222"
        static let otherInstallation = "33333333-3333-4333-8333-333333333333"

        static func insertUser(_ sql: any SQLDatabase, id: String = user, email: String = "Editor@Example.test") async throws {
            try await sql.raw("""
                INSERT INTO users (id, email, display_name, password_hash)
                VALUES ('\(unsafeRaw: id)', '\(unsafeRaw: email)', 'Example', 'not-a-real-hash')
                """).run()
        }

        static func insertInstallation(_ sql: any SQLDatabase, id: String = installation) async throws {
            try await sql.raw("INSERT INTO installations (id, platform, app_version) VALUES ('\(unsafeRaw: id)', 'ios', '2.0.0')").run()
        }

        static func insertAsset(_ sql: any SQLDatabase, id: String, kind: String = "audio", mime: String = "audio/mpeg") async throws {
            try await sql.raw("""
                INSERT INTO assets (id, kind, mime_type, byte_size, sha256, object_key, status, verified_at)
                VALUES ('\(unsafeRaw: id)', '\(unsafeRaw: kind)', '\(unsafeRaw: mime)', 100, '\(unsafeRaw: String(repeating: "a", count: 64))',
                        'assets/\(unsafeRaw: id)/v1', 'ready', now())
                """).run()
        }

        @Test("Admin emails are unique case-insensitively")
        func emailUniqueness() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                try await Self.insertUser(sql)
                await DB.expectFailure(sql, sqlState: "23505", """
                    INSERT INTO users (email, display_name, password_hash) VALUES ('editor@example.TEST', 'Other', 'x')
                    """)
            }
        }

        @Test("A refresh token belongs to exactly one subject (user or installation)")
        func refreshTokenSubject() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                try await Self.insertUser(sql)
                try await Self.insertInstallation(sql)
                let family = UUID().uuidString
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO refresh_tokens (family_id, token_hash, expires_at) VALUES ('\(family)', 'h0', now() + interval '1 day')
                    """)
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO refresh_tokens (family_id, user_id, installation_id, token_hash, expires_at)
                    VALUES ('\(family)', '\(Self.user)', '\(Self.installation)', 'h1', now() + interval '1 day')
                    """)
                try await sql.raw("""
                    INSERT INTO refresh_tokens (family_id, user_id, token_hash, expires_at)
                    VALUES ('\(unsafeRaw: family)', '\(unsafeRaw: Self.user)', 'h2', now() + interval '1 day')
                    """).run()
                await DB.expectFailure(sql, sqlState: "23505", """
                    INSERT INTO refresh_tokens (family_id, installation_id, token_hash, expires_at)
                    VALUES ('\(family)', '\(Self.installation)', 'h2', now() + interval '1 day')
                    """)
            }
        }

        @Test("Asset kind and MIME type must agree; replacements carry version > 1")
        func assetRules() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO assets (kind, mime_type, byte_size, sha256, object_key)
                    VALUES ('audio', 'image/png', 1, '\(String(repeating: "b", count: 64))', 'k1')
                    """)
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO assets (kind, mime_type, byte_size, sha256, object_key)
                    VALUES ('audio', 'audio/mpeg', 1, 'NOT-A-CHECKSUM', 'k2')
                    """)
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO assets (kind, mime_type, byte_size, sha256, object_key, status)
                    VALUES ('audio', 'audio/mpeg', 1, '\(String(repeating: "b", count: 64))', 'k3', 'ready')
                    """)
                let original = UUID().uuidString.lowercased()
                try await Self.insertAsset(sql, id: original)
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO assets (kind, mime_type, byte_size, sha256, object_key, replaces_asset_id, version)
                    VALUES ('audio', 'audio/mpeg', 1, '\(String(repeating: "c", count: 64))', 'k4', '\(original)', 1)
                    """)
                try await sql.raw("""
                    INSERT INTO assets (kind, mime_type, byte_size, sha256, object_key, replaces_asset_id, version)
                    VALUES ('audio', 'audio/mpeg', 1, '\(unsafeRaw: String(repeating: "c", count: 64))', 'k5', '\(unsafeRaw: original)', 2)
                    """).run()
            }
        }

        @Test("Category order can be swapped in one transaction but never duplicated")
        func categoryReorder() async throws {
            try await DB.withDatabase(migrate: true) { app, sql in
                try await sql.raw("""
                    INSERT INTO categories (id, title, sort_order) VALUES
                    ('aaaaaaaa-0000-4000-8000-000000000001', 'A', 0), ('aaaaaaaa-0000-4000-8000-000000000002', 'B', 1)
                    """).run()
                await DB.expectFailure(sql, sqlState: "23505", "UPDATE categories SET sort_order = 0 WHERE title = 'B'")
                try await DB.inTransaction(app, [
                    "SET CONSTRAINTS categories_sort_order_key DEFERRED",
                    "UPDATE categories SET sort_order = 1 WHERE title = 'A'",
                    "UPDATE categories SET sort_order = 0 WHERE title = 'B'",
                ])
                // Deferred is not a loophole: a duplicate left at COMMIT still fails.
                await DB.expectTransactionFailure(app, sqlState: "23505", [
                    "SET CONSTRAINTS categories_sort_order_key DEFERRED",
                    "UPDATE categories SET sort_order = 0 WHERE title = 'A'",
                ])
                let first = try await sql.raw("SELECT title FROM categories ORDER BY sort_order LIMIT 1").first()
                #expect(try first?.decode(column: "title", as: String.self) == "B")
            }
        }

        @Test("A word's primary image must be one of its images (checked at commit)")
        func primaryImageMembership() async throws {
            try await DB.withDatabase(migrate: true) { app, sql in
                let image = "bbbbbbbb-0000-4000-8000-000000000001"
                try await Self.insertAsset(sql, id: image, kind: "image", mime: "image/png")
                await DB.expectTransactionFailure(app, sqlState: "23503", [
                    "INSERT INTO words (id, primary_image_asset_id) VALUES ('cccccccc-0000-4000-8000-000000000001', '\(image)')",
                ])
                try await DB.inTransaction(app, [
                    "INSERT INTO words (id, primary_image_asset_id) VALUES ('cccccccc-0000-4000-8000-000000000002', '\(image)')",
                    "INSERT INTO word_image_assets (word_id, asset_id, sort_order) VALUES ('cccccccc-0000-4000-8000-000000000002', '\(image)', 0)",
                ])
                do { let words = try await DB.count(sql, "SELECT count(*) FROM words"); #expect(words == 1) }
            }
        }

        @Test("Written forms: one per script per word; duplicates are found case-insensitively")
        func writtenForms() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                try await sql.raw("INSERT INTO words (id) VALUES ('dddddddd-0000-4000-8000-000000000001'), ('dddddddd-0000-4000-8000-000000000002')").run()
                try await sql.raw("""
                    INSERT INTO word_written_forms (word_id, script, value, verification_status)
                    VALUES ('dddddddd-0000-4000-8000-000000000001', 'Latn', 'Vaangan', 'legacy')
                    """).run()
                await DB.expectFailure(sql, sqlState: "23505", """
                    INSERT INTO word_written_forms (word_id, script, value, verification_status)
                    VALUES ('dddddddd-0000-4000-8000-000000000001', 'Latn', 'Other', 'legacy')
                    """)
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO word_written_forms (word_id, script, value, verification_status)
                    VALUES ('dddddddd-0000-4000-8000-000000000002', 'Arab', 'x', 'verified')
                    """)
                let duplicates = try await DB.count(sql, """
                    SELECT count(*) FROM word_written_forms WHERE script = 'Latn' AND normalized_value = lower(btrim('  vaangan '))
                    """)
                #expect(duplicates == 1)
            }
        }

        @Test("Every draft change increments the draft revision")
        func draftRevision() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                let start = try await DB.count(sql, "SELECT revision AS count FROM content_draft_state")
                try await sql.raw("INSERT INTO words (id) VALUES ('eeeeeeee-0000-4000-8000-000000000001')").run()
                try await sql.raw("UPDATE words SET notes = 'n' WHERE id = 'eeeeeeee-0000-4000-8000-000000000001'").run()
                try await sql.raw("INSERT INTO categories (title, sort_order) VALUES ('C', 0)").run()
                let end = try await DB.count(sql, "SELECT revision AS count FROM content_draft_state")
                #expect(end == start + 3)
            }
        }

        @Test("Published snapshots are immutable and at most one publication is active")
        func publishing() async throws {
            try await DB.withDatabase(migrate: true) { app, sql in
                let sha = String(repeating: "d", count: 64)
                for version in [1, 2] {
                    try await sql.raw("""
                        INSERT INTO content_versions (version, schema_version, source, package, package_sha256, package_byte_size, manifest, manifest_sha256, package_object_key, manifest_object_key)
                        VALUES (\(unsafeRaw: "\(version)"), 1, 'publish', '{}', '\(unsafeRaw: sha)', 2, '{}', '\(unsafeRaw: sha)', 'p/\(unsafeRaw: "\(version)")', 'm/\(unsafeRaw: "\(version)")')
                        """).run()
                }
                await DB.expectFailure(sql, sqlState: "23001", "UPDATE content_versions SET package = '{\"x\":1}' WHERE version = 1")
                await DB.expectFailure(sql, sqlState: "23001", "DELETE FROM content_versions WHERE version = 1")
                await DB.expectFailure(sql, sqlState: "23514", """
                    INSERT INTO content_versions (version, schema_version, source, package, package_sha256, package_byte_size, manifest, manifest_sha256, package_object_key, manifest_object_key)
                    VALUES (3, 1, 'rollback', '{}', '\(sha)', 2, '{}', '\(sha)', 'p/3', 'm/3')
                    """)
                try await sql.raw("INSERT INTO content_publications (version, notes, is_active) VALUES (1, 'first', true)").run()
                await DB.expectFailure(sql, sqlState: "23505", "INSERT INTO content_publications (version, notes, is_active) VALUES (2, 'second', true)")
                try await DB.inTransaction(app, [
                    "UPDATE content_publications SET is_active = false WHERE version = 1",
                    "INSERT INTO content_publications (version, notes, is_active) VALUES (2, 'second', true)",
                ])
                do { let actual = try await DB.count(sql, "SELECT count(*) FROM content_publications WHERE is_active"); #expect(actual == 1) }
            }
        }

        @Test("Progress events are idempotent by eventId; once-only events are enforced")
        func progressEvents() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                try await Self.insertInstallation(sql)
                try await Self.insertInstallation(sql, id: Self.otherInstallation)
                let insert = { (eventId: String, installation: String, type: String, payload: String) -> String in
                    """
                    INSERT INTO progress_events (event_id, installation_id, type, payload_version, content_version, occurred_at, payload, status)
                    VALUES ('\(eventId)', '\(installation)', '\(type)', 1, 0, now(), '\(payload)', 'accepted')
                    ON CONFLICT (event_id) DO NOTHING RETURNING event_id
                    """
                }
                let first = try await sql.raw("\(unsafeRaw: insert("f0000000-0000-4000-8000-000000000001", Self.installation, "dailyGoalMet", #"{"localDate":"2026-12-16","goalXp":20}"#))").all()
                let retry = try await sql.raw("\(unsafeRaw: insert("f0000000-0000-4000-8000-000000000001", Self.installation, "dailyGoalMet", #"{"localDate":"2026-12-16","goalXp":20}"#))").all()
                #expect(first.count == 1)
                #expect(retry.isEmpty, "A retried eventId must insert nothing")

                await DB.expectFailure(sql, sqlState: "23505", insert("f0000000-0000-4000-8000-000000000002", Self.installation, "dailyGoalMet", #"{"localDate":"2026-12-16","goalXp":40}"#))
                try await sql.raw("\(unsafeRaw: insert("f0000000-0000-4000-8000-000000000003", Self.otherInstallation, "dailyGoalMet", #"{"localDate":"2026-12-16","goalXp":20}"#))").run()

                try await sql.raw("\(unsafeRaw: insert("f0000000-0000-4000-8000-000000000004", Self.installation, "legacyProgressImported", #"{"source":"v2LearnerProfile","totalXp":95,"lessons":[]}"#))").run()
                await DB.expectFailure(sql, sqlState: "23505", insert("f0000000-0000-4000-8000-000000000005", Self.installation, "legacyProgressImported", #"{"source":"v2LearnerProfile","totalXp":95,"lessons":[]}"#))

                try await sql.raw("\(unsafeRaw: insert("f0000000-0000-4000-8000-000000000006", Self.installation, "achievementUnlocked", #"{"achievementKey":"firstLesson"}"#))").run()
                await DB.expectFailure(sql, sqlState: "23505", insert("f0000000-0000-4000-8000-000000000007", Self.installation, "achievementUnlocked", #"{"achievementKey":"firstLesson"}"#))

                await DB.expectFailure(sql, sqlState: "23514", insert("f0000000-0000-4000-8000-000000000008", Self.installation, "lessonCompleted", "{}"))
                await DB.expectFailure(sql, sqlState: "23001", "UPDATE progress_events SET xp_awarded = 100")

                // Deleting an installation removes its data (privacy: data deletion).
                try await sql.raw("DELETE FROM installations WHERE id = '\(unsafeRaw: Self.installation)'").run()
                do { let actual = try await DB.count(sql, "SELECT count(*) FROM progress_events WHERE installation_id = '\(Self.installation)'"); #expect(actual == 0) }
            }
        }

        @Test("The audit log is append-only")
        func auditLog() async throws {
            try await DB.withDatabase(migrate: true) { _, sql in
                try await Self.insertUser(sql)
                try await sql.raw("""
                    INSERT INTO audit_logs (actor_type, actor_user_id, actor_email, action, entity_type, entity_id, after)
                    VALUES ('user', '\(unsafeRaw: Self.user)', 'editor@example.test', 'word.created', 'word', gen_random_uuid(), '{}')
                    """).run()
                await DB.expectFailure(sql, sqlState: "23514", "INSERT INTO audit_logs (actor_type, action, entity_type) VALUES ('user', 'word.created', 'word')")
                await DB.expectFailure(sql, sqlState: "23514", "INSERT INTO audit_logs (actor_type, action, entity_type) VALUES ('system', 'not an action', 'word')")
                await DB.expectFailure(sql, sqlState: "23001", "UPDATE audit_logs SET action = 'word.deleted'")
                await DB.expectFailure(sql, sqlState: "23001", "DELETE FROM audit_logs")
                // Deleting the user keeps the history (actor_user_id set to NULL, email snapshot kept).
                try await sql.raw("DELETE FROM users WHERE id = '\(unsafeRaw: Self.user)'").run()
            }
        }
    }
}
