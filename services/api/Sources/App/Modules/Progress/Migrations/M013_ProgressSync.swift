/// Streaks count local days with a finished lesson, and a play-through or review session counts once
/// even when it is sent again under a new event ID (contract 1.0.0-rc.3).
struct M013_ProgressSync: SQLMigration {
    let name = "v1.013-progress-sync"

    var up: [String] {
        [
            "ALTER TABLE installation_progress RENAME COLUMN last_goal_date TO last_active_date",
            "ALTER TABLE progress_events ADD COLUMN local_date date",
            """
            ALTER TABLE progress_events ADD CONSTRAINT progress_events_local_date_check
                CHECK (type <> 'lessonCompleted' OR status = 'rejected' OR local_date IS NOT NULL)
            """,
            """
            CREATE UNIQUE INDEX progress_events_attempt_once_idx ON progress_events (installation_id, (payload ->> 'lessonAttemptId'))
                WHERE type = 'lessonCompleted' AND status = 'accepted'
            """,
            """
            CREATE UNIQUE INDEX progress_events_review_once_idx ON progress_events (installation_id, (payload ->> 'reviewSessionId'))
                WHERE type = 'reviewCompleted' AND status = 'accepted'
            """,
        ]
    }

    var down: [String] {
        [
            "DROP INDEX progress_events_review_once_idx",
            "DROP INDEX progress_events_attempt_once_idx",
            "ALTER TABLE progress_events DROP CONSTRAINT progress_events_local_date_check",
            "ALTER TABLE progress_events DROP COLUMN local_date",
            "ALTER TABLE installation_progress RENAME COLUMN last_active_date TO last_goal_date",
        ]
    }
}
