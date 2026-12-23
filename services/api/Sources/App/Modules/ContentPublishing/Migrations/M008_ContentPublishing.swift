/// Immutable published snapshots (`content_versions`) and their publication records
/// (`content_publications`, at most one active). Rollback = a new version copied from an old one.
struct M008_ContentPublishing: SQLMigration {
    let name = "v1.008-content-publishing"

    var up: [String] {
        [
            """
            CREATE TABLE content_versions (
                version integer PRIMARY KEY CHECK (version >= 1),
                schema_version integer NOT NULL CHECK (schema_version >= 1),
                source text NOT NULL CHECK (source IN ('publish', 'rollback', 'seed')),
                package jsonb NOT NULL CHECK (jsonb_typeof(package) = 'object'),
                \(SQLFragments.sha256Column("package_sha256")),
                package_byte_size integer NOT NULL CHECK (package_byte_size >= 1),
                manifest jsonb NOT NULL CHECK (jsonb_typeof(manifest) = 'object'),
                \(SQLFragments.sha256Column("manifest_sha256")),
                package_object_key text NOT NULL UNIQUE,
                manifest_object_key text NOT NULL UNIQUE,
                draft_revision bigint CHECK (draft_revision >= 0),
                rolled_back_from_version integer REFERENCES content_versions (version) ON DELETE RESTRICT,
                -- No foreign key: an FK action would UPDATE this immutable table.
                created_by uuid,
                created_at timestamptz NOT NULL DEFAULT now(),
                CHECK ((source = 'rollback') = (rolled_back_from_version IS NOT NULL)),
                CHECK (rolled_back_from_version IS NULL OR rolled_back_from_version < version)
            )
            """,
            // Published snapshots are never mutated or deleted.
            SQLFragments.appendOnlyTrigger("content_versions"),
            """
            CREATE TABLE content_publications (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                version integer NOT NULL UNIQUE REFERENCES content_versions (version) ON DELETE RESTRICT,
                published_by uuid REFERENCES users (id) ON DELETE SET NULL,
                published_at timestamptz NOT NULL DEFAULT now(),
                notes text NOT NULL CHECK (char_length(notes) BETWEEN 1 AND 2000),
                is_active boolean NOT NULL DEFAULT false,
                activated_at timestamptz,
                deactivated_at timestamptz
            )
            """,
            "CREATE UNIQUE INDEX content_publications_single_active_idx ON content_publications (is_active) WHERE is_active",
            "CREATE INDEX content_publications_published_at_idx ON content_publications (published_at DESC)",
        ]
    }

    var down: [String] { ["DROP TABLE content_publications", "DROP TABLE content_versions"] }
}
