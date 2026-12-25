/// Audio and image asset metadata. Binaries live only in object storage (`object_key`).
/// Assets are immutable per version: a replacement is a new row with `replaces_asset_id`.
struct M003_Assets: SQLMigration {
    let name = "v1.003-assets"

    var up: [String] {
        [
            """
            CREATE TABLE assets (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                legacy_key text UNIQUE,
                kind text NOT NULL CHECK (kind IN ('audio', 'image')),
                mime_type text NOT NULL CHECK (mime_type IN ('audio/mpeg', 'image/png', 'image/jpeg', 'image/webp')),
                byte_size bigint NOT NULL CHECK (byte_size BETWEEN 1 AND 5242880),
                \(SQLFragments.sha256Column("sha256")),
                object_key text NOT NULL UNIQUE,
                version integer NOT NULL DEFAULT 1 CHECK (version >= 1),
                replaces_asset_id uuid REFERENCES assets (id) ON DELETE RESTRICT,
                original_filename text CHECK (char_length(original_filename) <= 255),
                duration_ms integer CHECK (duration_ms >= 0),
                width integer CHECK (width BETWEEN 1 AND 4096),
                height integer CHECK (height BETWEEN 1 AND 4096),
                alt_text text CHECK (char_length(alt_text) <= 500),
                status text NOT NULL DEFAULT 'pendingUpload' CHECK (status IN ('pendingUpload', 'processing', 'ready', 'failed', 'archived')),
                failure_reasons text[] NOT NULL DEFAULT '{}',
                uploaded_by uuid REFERENCES users (id) ON DELETE SET NULL,
                verified_at timestamptz,
                \(SQLFragments.timestamps),
                CHECK ((kind = 'audio' AND mime_type = 'audio/mpeg') OR (kind = 'image' AND mime_type IN ('image/png', 'image/jpeg', 'image/webp'))),
                CHECK (kind = 'image' OR (width IS NULL AND height IS NULL)),
                CHECK ((replaces_asset_id IS NULL) = (version = 1)),
                CHECK (status <> 'ready' OR verified_at IS NOT NULL)
            )
            """,
            "CREATE INDEX assets_kind_status_idx ON assets (kind, status)",
            "CREATE INDEX assets_created_at_idx ON assets (created_at DESC, id)",
            "CREATE INDEX assets_sha256_idx ON assets (sha256)",
            "CREATE INDEX assets_replaces_asset_id_idx ON assets (replaces_asset_id) WHERE replaces_asset_id IS NOT NULL",
            SQLFragments.updatedAtTrigger("assets"),
        ]
    }

    var down: [String] { ["DROP TABLE assets"] }
}
