import Fluent
import FluentPostgresDriver
import SQLKit
import Vapor

extension Database {
    /// The SQL interface of a Fluent connection. Every database here is PostgreSQL.
    var sql: any SQLDatabase {
        guard let sql = self as? any SQLDatabase else { fatalError("The API requires an SQL database") }
        return sql
    }
}

extension SQLDatabase {
    /// Runs a query whose rows have one text column `doc` holding JSON, and decodes each row.
    func documents<T: Decodable>(_ type: T.Type, _ query: SQLQueryString) async throws -> [T] {
        let decoder = CanonicalJSON.decoder
        return try await raw(query).all().map { row in
            try decoder.decode(T.self, from: Data(row.decode(column: "doc", as: String.self).utf8))
        }
    }

    func exists(_ query: SQLQueryString) async throws -> Bool {
        try await raw("SELECT 1 AS one \(query) LIMIT 1").first() != nil
    }

    func integer(_ query: SQLQueryString, column: String = "value") async throws -> Int {
        guard let row = try await raw(query).first() else { return 0 }
        return try row.decode(column: column, as: Int.self)
    }

    /// Of `ids`, those with no row in `table`. `table` is always a literal in this codebase.
    func missingIDs(_ ids: [EntityID], in table: String) async throws -> Set<EntityID> {
        guard !ids.isEmpty else { return [] }
        let rows = try await raw("""
            SELECT DISTINCT i.id::text AS id FROM \(idList(ids)) AS i(id)
            WHERE NOT EXISTS (SELECT 1 FROM \(unsafeRaw: table) t WHERE t.id = i.id)
            """).all()
        return Set(try rows.compactMap { EntityID(try $0.decode(column: "id", as: String.self)) })
    }

    private func idList(_ ids: [EntityID]) throws -> SQLQueryString {
        "(SELECT value::uuid FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(ids))::jsonb))"
    }
}

enum SQLText {
    /// ISO-8601 UTC with seconds, as the contract's date-time fields.
    static func timestamp(_ column: String) -> String {
        "to_char(\(column) AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"')"
    }

    static func microseconds(_ column: String) -> String {
        "(extract(epoch FROM \(column)) * 1000000)::bigint"
    }

    /// Escapes LIKE wildcards so user input is matched literally.
    static func likePattern(containing text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        return "%\(escaped)%"
    }
}

extension Database {
    /// Runs a change to the editable draft. The single `content_draft_state` row is locked first, so
    /// draft changes are applied one at a time: uniqueness checks cannot race and writers cannot
    /// deadlock. Admin edits are rare and short, so the serialisation costs nothing noticeable.
    func draftTransaction<T: Sendable>(_ body: @escaping @Sendable (any SQLDatabase) async throws -> T) async throws -> T {
        try await transaction { database in
            let sql = database.sql
            try await sql.raw("SELECT revision FROM content_draft_state WHERE id = 1 FOR UPDATE").run()
            // Reordering may pass through temporary duplicates; check at commit.
            try await sql.raw("SET CONSTRAINTS ALL DEFERRED").run()
            return try await body(sql)
        }
    }
}
