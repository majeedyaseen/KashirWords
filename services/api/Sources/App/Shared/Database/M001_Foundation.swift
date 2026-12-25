/// Extensions, shared trigger functions and the single-row draft state.
struct M001_Foundation: SQLMigration {
    let name = "v1.001-foundation"

    var up: [String] {
        [
            // Trigram indexes for case-insensitive substring search (`q` on /admin/words).
            "CREATE EXTENSION IF NOT EXISTS pg_trgm",
            """
            CREATE FUNCTION kw_set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                NEW.updated_at := now();
                RETURN NEW;
            END $$
            """,
            // Immutable / append-only tables (published snapshots, audit log, progress events).
            """
            CREATE FUNCTION kw_forbid_mutation() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                RAISE EXCEPTION '% on % is not allowed: rows are immutable', TG_OP, TG_TABLE_NAME
                    USING ERRCODE = 'restrict_violation';
            END $$
            """,
            // Every change to the editable draft increments one counter (ValidationReport.draftRevision,
            // PublishRequest.expectedDraftRevision).
            """
            CREATE TABLE content_draft_state (
                id smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
                revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0),
                updated_at timestamptz NOT NULL DEFAULT now()
            )
            """,
            "INSERT INTO content_draft_state (id, revision) VALUES (1, 0)",
            """
            CREATE FUNCTION kw_bump_draft_revision() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                UPDATE content_draft_state SET revision = revision + 1, updated_at = now() WHERE id = 1;
                RETURN NULL;
            END $$
            """,
        ]
    }

    var down: [String] {
        [
            "DROP FUNCTION kw_bump_draft_revision()",
            "DROP TABLE content_draft_state",
            "DROP FUNCTION kw_forbid_mutation()",
            "DROP FUNCTION kw_set_updated_at()",
            "DROP EXTENSION IF EXISTS pg_trgm",
        ]
    }
}
