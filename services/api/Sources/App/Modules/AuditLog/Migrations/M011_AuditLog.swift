/// Append-only audit trail of admin and system changes (contract AuditEntry).
struct M011_AuditLog: SQLMigration {
    let name = "v1.011-audit-log"

    var up: [String] {
        [
            """
            CREATE TABLE audit_logs (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                occurred_at timestamptz NOT NULL DEFAULT now(),
                actor_type text NOT NULL CHECK (actor_type IN ('user', 'system', 'command')),
                -- No foreign key: an FK action would UPDATE this append-only table. Users are
                -- deactivated, not deleted; the email snapshot keeps history readable either way.
                actor_user_id uuid,
                actor_email text,
                action text NOT NULL CHECK (action ~ '^[a-zA-Z]+\\.[a-zA-Z]+$'),
                entity_type text NOT NULL CHECK (entity_type IN ('word', 'category', 'lesson', 'learningPath', 'asset', 'publication', 'user', 'rewardConfiguration', 'featureConfiguration', 'entitlementConfiguration')),
                entity_id uuid,
                before jsonb,
                after jsonb,
                request_id text CHECK (char_length(request_id) <= 128),
                CHECK (actor_type <> 'user' OR actor_email IS NOT NULL)
            )
            """,
            "CREATE INDEX audit_logs_occurred_at_idx ON audit_logs (occurred_at DESC, id)",
            "CREATE INDEX audit_logs_entity_idx ON audit_logs (entity_type, entity_id, occurred_at DESC)",
            "CREATE INDEX audit_logs_actor_idx ON audit_logs (actor_user_id, occurred_at DESC) WHERE actor_user_id IS NOT NULL",
            SQLFragments.appendOnlyTrigger("audit_logs"),
        ]
    }

    var down: [String] { ["DROP TABLE audit_logs"] }
}
