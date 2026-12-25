/// Achievement definitions, identified by a stable key (contract `achievementKeys`).
struct M009_Achievements: SQLMigration {
    let name = "v1.009-achievements"

    var up: [String] {
        [
            """
            CREATE TABLE achievements (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                key text NOT NULL UNIQUE CHECK (key ~ '^[a-zA-Z0-9._-]{1,64}$'),
                title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
                description text CHECK (char_length(description) <= 500),
                -- Versioned unlock criteria, e.g. {"version":1,"type":"lessonsCompleted","count":5}.
                criteria jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(criteria) = 'object'),
                xp_reward integer NOT NULL DEFAULT 0 CHECK (xp_reward >= 0),
                sort_order integer NOT NULL DEFAULT 0 CHECK (sort_order >= 0),
                status \(SQLFragments.contentStatus),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps)
            )
            """,
            SQLFragments.updatedAtTrigger("achievements"),
        ]
    }

    var down: [String] { ["DROP TABLE achievements"] }
}
