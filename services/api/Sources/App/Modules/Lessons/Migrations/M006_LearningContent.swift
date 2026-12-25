/// Learning paths and units, lessons, lesson words, exercise steps and their versioned JSON
/// configuration (validated against contracts/schemas/exercise-<type>.schema.json by the service).
struct M006_LearningContent: SQLMigration {
    let name = "v1.006-learning-content"

    static let draftTables = ["learning_paths", "learning_path_units", "lessons", "lesson_words", "exercises", "lesson_asset_assignments"]

    var up: [String] {
        [
            """
            CREATE TABLE learning_paths (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                legacy_key text UNIQUE,
                title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
                status \(SQLFragments.contentStatus),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                created_by uuid REFERENCES users (id) ON DELETE SET NULL,
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps)
            )
            """,
            """
            CREATE TABLE learning_path_units (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                learning_path_id uuid NOT NULL REFERENCES learning_paths (id) ON DELETE CASCADE,
                legacy_key text UNIQUE,
                title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
                category_id uuid NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
                location_key text CHECK (char_length(location_key) <= 64),
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                \(SQLFragments.timestamps),
                CONSTRAINT learning_path_units_sort_order_key UNIQUE (learning_path_id, sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX learning_path_units_category_id_idx ON learning_path_units (category_id)",
            """
            CREATE TABLE lessons (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                legacy_key text UNIQUE,
                title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
                category_id uuid REFERENCES categories (id) ON DELETE RESTRICT,
                -- Placement in a learning path (LearningPathUnit.lessonIds order).
                unit_id uuid REFERENCES learning_path_units (id) ON DELETE SET NULL,
                unit_sort_order integer CHECK (unit_sort_order >= 0),
                reward_configuration_id uuid REFERENCES reward_configurations (id) ON DELETE RESTRICT,
                entitlement text NOT NULL DEFAULT 'free' CHECK (entitlement IN ('free', 'plus')),
                status \(SQLFragments.contentStatus),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                created_by uuid REFERENCES users (id) ON DELETE SET NULL,
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps),
                CHECK ((unit_id IS NULL) = (unit_sort_order IS NULL)),
                CONSTRAINT lessons_unit_sort_order_key UNIQUE (unit_id, unit_sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX lessons_category_id_idx ON lessons (category_id)",
            "CREATE INDEX lessons_status_idx ON lessons (status)",
            """
            CREATE TABLE lesson_words (
                lesson_id uuid NOT NULL REFERENCES lessons (id) ON DELETE CASCADE,
                word_id uuid NOT NULL REFERENCES words (id) ON DELETE RESTRICT,
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                created_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (lesson_id, word_id),
                CONSTRAINT lesson_words_sort_order_key UNIQUE (lesson_id, sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX lesson_words_word_id_idx ON lesson_words (word_id)",
            // Content-addressed, immutable configuration blobs shared by identical exercise steps.
            """
            CREATE TABLE exercise_configurations (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                exercise_type text NOT NULL CHECK (exercise_type ~ '^[a-zA-Z]{1,64}$'),
                schema_version integer NOT NULL DEFAULT 1 CHECK (schema_version >= 1),
                config jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(config) = 'object'),
                \(SQLFragments.sha256Column("config_sha256")),
                created_at timestamptz NOT NULL DEFAULT now(),
                UNIQUE (exercise_type, schema_version, config_sha256)
            )
            """,
            SQLFragments.appendOnlyTrigger("exercise_configurations", operations: "UPDATE"),
            """
            CREATE TABLE exercises (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                lesson_id uuid NOT NULL REFERENCES lessons (id) ON DELETE CASCADE,
                sort_order integer NOT NULL CHECK (sort_order >= 0),
                -- Free text so stored rows survive new types; the service accepts only known ExerciseType values.
                exercise_type text NOT NULL CHECK (exercise_type ~ '^[a-zA-Z]{1,64}$'),
                question_count integer NOT NULL CHECK (question_count BETWEEN 1 AND 20),
                difficulty text NOT NULL CHECK (difficulty IN ('beginner', 'intermediate', 'advanced')),
                answer_choice_count integer CHECK (answer_choice_count BETWEEN 2 AND 6),
                modes text[] NOT NULL DEFAULT '{}' CHECK (modes <@ ARRAY['pictures', 'words']::text[]),
                configuration_id uuid NOT NULL REFERENCES exercise_configurations (id) ON DELETE RESTRICT,
                \(SQLFragments.timestamps),
                CONSTRAINT exercises_sort_order_key UNIQUE (lesson_id, sort_order) DEFERRABLE INITIALLY IMMEDIATE
            )
            """,
            "CREATE INDEX exercises_configuration_id_idx ON exercises (configuration_id)",
            """
            CREATE TABLE lesson_asset_assignments (
                lesson_id uuid NOT NULL REFERENCES lessons (id) ON DELETE CASCADE,
                asset_id uuid NOT NULL REFERENCES assets (id) ON DELETE RESTRICT,
                role text NOT NULL CHECK (role IN ('cover', 'illustration')),
                sort_order integer NOT NULL DEFAULT 0 CHECK (sort_order >= 0),
                created_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (lesson_id, asset_id, role)
            )
            """,
            "CREATE INDEX lesson_asset_assignments_asset_id_idx ON lesson_asset_assignments (asset_id)",
        ]
        + ["learning_paths", "learning_path_units", "lessons", "exercises"].map(SQLFragments.updatedAtTrigger)
        + Self.draftTables.map(SQLFragments.draftRevisionTrigger)
    }

    var down: [String] {
        [
            "DROP TABLE lesson_asset_assignments",
            "DROP TABLE exercises",
            "DROP TABLE exercise_configurations",
            "DROP TABLE lesson_words",
            "DROP TABLE lessons",
            "DROP TABLE learning_path_units",
            "DROP TABLE learning_paths",
        ]
    }
}
