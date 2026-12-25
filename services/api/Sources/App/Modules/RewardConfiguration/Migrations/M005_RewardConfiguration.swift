/// XP and star rules (contract RewardConfiguration). Exactly one default configuration.
struct M005_RewardConfiguration: SQLMigration {
    let name = "v1.005-reward-configuration"

    var up: [String] {
        [
            """
            CREATE TABLE reward_configurations (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                key text NOT NULL UNIQUE CHECK (key ~ '^[a-zA-Z0-9._-]{1,64}$'),
                xp_per_correct integer NOT NULL CHECK (xp_per_correct >= 0),
                perfect_lesson_bonus integer NOT NULL CHECK (perfect_lesson_bonus >= 0),
                review_bonus integer NOT NULL CHECK (review_bonus >= 0),
                replay_xp_scale numeric(4, 3) NOT NULL CHECK (replay_xp_scale BETWEEN 0 AND 1),
                -- [{minimumAccuracy, stars}] ascending; validated by the service against the contract.
                star_thresholds jsonb NOT NULL CHECK (jsonb_typeof(star_thresholds) = 'array' AND jsonb_array_length(star_thresholds) >= 1),
                daily_goal_options integer[] NOT NULL DEFAULT '{}',
                quick_challenge_seconds integer CHECK (quick_challenge_seconds >= 1),
                explorer_word_count integer CHECK (explorer_word_count >= 1),
                lesson_milestone integer CHECK (lesson_milestone >= 1),
                is_default boolean NOT NULL DEFAULT false,
                status \(SQLFragments.contentStatus),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps)
            )
            """,
            "CREATE UNIQUE INDEX reward_configurations_single_default_idx ON reward_configurations (is_default) WHERE is_default",
            SQLFragments.updatedAtTrigger("reward_configurations"),
            SQLFragments.draftRevisionTrigger("reward_configurations"),
        ]
    }

    var down: [String] { ["DROP TABLE reward_configurations"] }
}
