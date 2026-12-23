/// Draft vocabulary: categories, words, written forms (ADR-0004), translations and their links.
struct M004_Lexicon: SQLMigration {
    let name = "v1.004-lexicon"

    static let draftTables = ["categories", "words", "word_written_forms", "word_translations", "word_category_assignments", "word_image_assets"]

    var up: [String] {
        [
            """
            CREATE TABLE categories (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                legacy_key text UNIQUE,
                title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
                description text CHECK (char_length(description) <= 2000),
                theme_key text CHECK (char_length(theme_key) <= 64),
                illustration_asset_id uuid REFERENCES assets (id) ON DELETE RESTRICT,
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                status \(SQLFragments.contentStatus),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                created_by uuid REFERENCES users (id) ON DELETE SET NULL,
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps),
                -- Deferrable so a reorder can swap positions inside one transaction.
                CONSTRAINT categories_sort_order_key UNIQUE (sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            """
            CREATE TABLE words (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                legacy_key text UNIQUE,
                schema_version integer NOT NULL DEFAULT 1 CHECK (schema_version = 1),
                status \(SQLFragments.contentStatus),
                notes text CHECK (char_length(notes) <= 2000),
                visual_kind text CHECK (visual_kind IN ('emoji', 'numeral', 'color')),
                visual_value text CHECK (char_length(visual_value) BETWEEN 1 AND 32),
                audio_asset_id uuid REFERENCES assets (id) ON DELETE RESTRICT,
                primary_image_asset_id uuid,
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                created_by uuid REFERENCES users (id) ON DELETE SET NULL,
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps),
                CHECK ((visual_kind IS NULL) = (visual_value IS NULL))
            )
            """,
            "CREATE INDEX words_status_idx ON words (status)",
            "CREATE INDEX words_updated_at_idx ON words (updated_at DESC, id)",
            "CREATE INDEX words_audio_asset_id_idx ON words (audio_asset_id) WHERE audio_asset_id IS NOT NULL",
            """
            CREATE TABLE word_written_forms (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                word_id uuid NOT NULL REFERENCES words (id) ON DELETE CASCADE,
                script text NOT NULL CHECK (script IN ('Arab', 'Deva', 'Latn')),
                value text NOT NULL CHECK (char_length(value) BETWEEN 1 AND 200 AND value = btrim(value)),
                normalized_value text GENERATED ALWAYS AS (lower(value)) STORED,
                verification_status text NOT NULL CHECK (verification_status IN ('legacy', 'unverified', 'verified')),
                verified_by uuid REFERENCES users (id) ON DELETE SET NULL,
                verified_at timestamptz,
                \(SQLFragments.timestamps),
                UNIQUE (word_id, script),
                CHECK (verification_status <> 'verified' OR verified_at IS NOT NULL)
            )
            """,
            // Duplicate detection (same script, case-insensitive) and `q` substring search.
            "CREATE INDEX word_written_forms_duplicate_idx ON word_written_forms (script, normalized_value)",
            "CREATE INDEX word_written_forms_search_idx ON word_written_forms USING gin (normalized_value gin_trgm_ops)",
            """
            CREATE TABLE word_translations (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                word_id uuid NOT NULL REFERENCES words (id) ON DELETE CASCADE,
                language text NOT NULL CHECK (char_length(language) BETWEEN 2 AND 35),
                value text NOT NULL CHECK (char_length(value) BETWEEN 1 AND 200 AND value = btrim(value)),
                normalized_value text GENERATED ALWAYS AS (lower(value)) STORED,
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                \(SQLFragments.timestamps),
                UNIQUE (word_id, language, normalized_value),
                CONSTRAINT word_translations_sort_order_key UNIQUE (word_id, sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX word_translations_search_idx ON word_translations USING gin (normalized_value gin_trgm_ops)",
            """
            CREATE TABLE word_category_assignments (
                word_id uuid NOT NULL REFERENCES words (id) ON DELETE CASCADE,
                category_id uuid NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
                sort_order integer NOT NULL DEFAULT 0 CHECK (sort_order >= 0),
                created_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (word_id, category_id)
            )
            """,
            "CREATE INDEX word_category_assignments_category_id_idx ON word_category_assignments (category_id)",
            """
            CREATE TABLE word_image_assets (
                word_id uuid NOT NULL REFERENCES words (id) ON DELETE CASCADE,
                asset_id uuid NOT NULL REFERENCES assets (id) ON DELETE RESTRICT,
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                created_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (word_id, asset_id),
                CONSTRAINT word_image_assets_sort_order_key UNIQUE (word_id, sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX word_image_assets_asset_id_idx ON word_image_assets (asset_id)",
            // The primary image must be one of the word's images (checked at commit).
            """
            ALTER TABLE words ADD CONSTRAINT words_primary_image_fkey
                FOREIGN KEY (id, primary_image_asset_id) REFERENCES word_image_assets (word_id, asset_id)
                DEFERRABLE INITIALLY DEFERRED
            """,
        ]
        + ["categories", "words", "word_written_forms", "word_translations"].map(SQLFragments.updatedAtTrigger)
        + Self.draftTables.map(SQLFragments.draftRevisionTrigger)
    }

    var down: [String] {
        [
            "ALTER TABLE words DROP CONSTRAINT words_primary_image_fkey",
            "DROP TABLE word_image_assets",
            "DROP TABLE word_category_assignments",
            "DROP TABLE word_translations",
            "DROP TABLE word_written_forms",
            "DROP TABLE words",
            "DROP TABLE categories",
        ]
    }
}
