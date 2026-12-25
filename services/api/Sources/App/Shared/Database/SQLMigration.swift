import Fluent
import SQLKit

/// A Fluent migration written as plain PostgreSQL DDL. Each direction runs in one transaction
/// (PostgreSQL DDL is transactional), so a failed migration leaves no partial schema.
/// The SQL is the documentation of the schema: see docs/DATA_MODEL.md.
protocol SQLMigration: AsyncMigration {
    /// Statements applied in order by `prepare`.
    var up: [String] { get }
    /// Statements applied in order by `revert`; must undo `up` completely.
    var down: [String] { get }
}

extension SQLMigration {
    func prepare(on database: any Database) async throws {
        try await run(up, on: database)
    }

    func revert(on database: any Database) async throws {
        try await run(down, on: database)
    }

    private func run(_ statements: [String], on database: any Database) async throws {
        try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else {
                throw SQLMigrationError.sqlUnsupported
            }
            for statement in statements {
                try await sql.raw("\(unsafeRaw: statement)").run()
            }
        }
    }
}

enum SQLMigrationError: Error {
    case sqlUnsupported
}

/// SQL fragments shared by migrations.
enum SQLFragments {
    static let contentStatus = "text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived'))"
    static let timestamps = """
        created_at timestamptz NOT NULL DEFAULT now(),
        updated_at timestamptz NOT NULL DEFAULT now()
        """

    static func sha256Column(_ name: String) -> String {
        "\(name) char(64) NOT NULL CHECK (\(name) ~ '^[a-f0-9]{64}$')"
    }

    static func updatedAtTrigger(_ table: String) -> String {
        "CREATE TRIGGER \(table)_set_updated_at BEFORE UPDATE ON \(table) FOR EACH ROW EXECUTE FUNCTION kw_set_updated_at()"
    }

    static func draftRevisionTrigger(_ table: String) -> String {
        "CREATE TRIGGER \(table)_bump_draft_revision AFTER INSERT OR UPDATE OR DELETE ON \(table) FOR EACH STATEMENT EXECUTE FUNCTION kw_bump_draft_revision()"
    }

    static func appendOnlyTrigger(_ table: String, operations: String = "UPDATE OR DELETE") -> String {
        "CREATE TRIGGER \(table)_append_only BEFORE \(operations) ON \(table) FOR EACH ROW EXECUTE FUNCTION kw_forbid_mutation()"
    }
}
