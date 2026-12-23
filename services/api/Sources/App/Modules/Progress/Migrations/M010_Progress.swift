/// Learner progress per anonymous installation (ADR-0005). `progress_events` is the source of
/// truth; the other tables are derived and can be rebuilt from accepted events.
struct M010_Progress: SQLMigration {
    let name = "v1.010-progress"

    var up: [String] {
        [
            """
            CREATE TABLE progress_events (
                event_id uuid PRIMARY KEY,
                installation_id uuid NOT NULL REFERENCES installations (id) ON DELETE CASCADE,
                type text NOT NULL CHECK (type IN ('exerciseAnswered', 'lessonCompleted', 'reviewCompleted', 'achievementUnlocked', 'dailyGoalMet', 'legacyProgressImported')),
                payload_version integer NOT NULL CHECK (payload_version >= 1),
                content_version integer NOT NULL CHECK (content_version >= 0),
                -- No foreign keys: published IDs outlive draft rows (snapshots are the reference).
                lesson_id uuid,
                word_id uuid,
                occurred_at timestamptz NOT NULL,
                received_at timestamptz NOT NULL DEFAULT now(),
                payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
                status text NOT NULL CHECK (status IN ('accepted', 'rejected')),
                reject_reason text CHECK (char_length(reject_reason) <= 64),
                xp_awarded integer NOT NULL DEFAULT 0 CHECK (xp_awarded >= 0),
                CHECK ((status = 'rejected') = (reject_reason IS NOT NULL)),
                CHECK (status = 'accepted' OR xp_awarded = 0),
                CHECK (type <> 'lessonCompleted' OR status = 'rejected' OR lesson_id IS NOT NULL)
            )
            """,
            "CREATE INDEX progress_events_installation_idx ON progress_events (installation_id, occurred_at)",
            // Once-only events, enforced by the database even under concurrent syncs.
            """
            CREATE UNIQUE INDEX progress_events_legacy_import_once_idx ON progress_events (installation_id)
                WHERE type = 'legacyProgressImported' AND status = 'accepted'
            """,
            """
            CREATE UNIQUE INDEX progress_events_achievement_once_idx ON progress_events (installation_id, (payload ->> 'achievementKey'))
                WHERE type = 'achievementUnlocked' AND status = 'accepted'
            """,
            """
            CREATE UNIQUE INDEX progress_events_daily_goal_once_idx ON progress_events (installation_id, (payload ->> 'localDate'))
                WHERE type = 'dailyGoalMet' AND status = 'accepted'
            """,
            // Events are never rewritten; deletion is allowed only by cascading an installation's data.
            SQLFragments.appendOnlyTrigger("progress_events", operations: "UPDATE"),
            """
            CREATE TABLE installation_progress (
                installation_id uuid PRIMARY KEY REFERENCES installations (id) ON DELETE CASCADE,
                total_xp integer NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
                current_streak_days integer NOT NULL DEFAULT 0 CHECK (current_streak_days >= 0),
                last_goal_date date,
                last_event_received_at timestamptz,
                updated_at timestamptz NOT NULL DEFAULT now()
            )
            """,
            """
            CREATE TABLE lesson_progress (
                installation_id uuid NOT NULL REFERENCES installations (id) ON DELETE CASCADE,
                lesson_id uuid NOT NULL,
                best_stars smallint NOT NULL DEFAULT 0 CHECK (best_stars BETWEEN 0 AND 3),
                best_accuracy numeric(5, 4) NOT NULL DEFAULT 0 CHECK (best_accuracy BETWEEN 0 AND 1),
                completed_count integer NOT NULL DEFAULT 0 CHECK (completed_count >= 0),
                xp_earned integer NOT NULL DEFAULT 0 CHECK (xp_earned >= 0),
                first_completed_at timestamptz,
                last_completed_at timestamptz,
                updated_at timestamptz NOT NULL DEFAULT now(),
                PRIMARY KEY (installation_id, lesson_id)
            )
            """,
            """
            CREATE TABLE installation_achievements (
                installation_id uuid NOT NULL REFERENCES installations (id) ON DELETE CASCADE,
                achievement_key text NOT NULL CHECK (achievement_key ~ '^[a-zA-Z0-9._-]{1,64}$'),
                unlocked_at timestamptz NOT NULL,
                event_id uuid NOT NULL REFERENCES progress_events (event_id) ON DELETE CASCADE,
                PRIMARY KEY (installation_id, achievement_key)
            )
            """,
            SQLFragments.updatedAtTrigger("installation_progress"),
            SQLFragments.updatedAtTrigger("lesson_progress"),
        ]
    }

    var down: [String] {
        ["DROP TABLE installation_achievements", "DROP TABLE lesson_progress", "DROP TABLE installation_progress", "DROP TABLE progress_events"]
    }
}
