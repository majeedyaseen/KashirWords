/// Publishing marks items `published` or `draft`. That is bookkeeping, not an edit: it must not
/// change `updated_at` or the draft revision, or every open editor would look out of date. The
/// shared trigger functions therefore skip a transaction that sets `kw.publishing`.
struct M012_PublishingStatus: SQLMigration {
    let name = "v1.012-publishing-status"

    static let beginStatusUpdate = "SELECT set_config('kw.publishing', 'on', true)"

    var up: [String] {
        [
            """
            CREATE OR REPLACE FUNCTION kw_set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                IF current_setting('kw.publishing', true) = 'on' THEN RETURN NEW; END IF;
                NEW.updated_at := now();
                RETURN NEW;
            END $$
            """,
            """
            CREATE OR REPLACE FUNCTION kw_bump_draft_revision() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                IF current_setting('kw.publishing', true) = 'on' THEN RETURN NULL; END IF;
                UPDATE content_draft_state SET revision = revision + 1, updated_at = now() WHERE id = 1;
                RETURN NULL;
            END $$
            """,
        ]
    }

    var down: [String] {
        [
            """
            CREATE OR REPLACE FUNCTION kw_set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                NEW.updated_at := now();
                RETURN NEW;
            END $$
            """,
            """
            CREATE OR REPLACE FUNCTION kw_bump_draft_revision() RETURNS trigger LANGUAGE plpgsql AS $$
            BEGIN
                UPDATE content_draft_state SET revision = revision + 1, updated_at = now() WHERE id = 1;
                RETURN NULL;
            END $$
            """,
        ]
    }
}
