/// Admin users, roles, anonymous installations (ADR-0005) and rotating refresh tokens.
struct M002_Identity: SQLMigration {
    let name = "v1.002-identity"

    var up: [String] {
        [
            """
            CREATE TABLE users (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                email text NOT NULL CHECK (char_length(email) BETWEEN 3 AND 254 AND email = btrim(email)),
                display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 120),
                password_hash text NOT NULL,
                is_active boolean NOT NULL DEFAULT true,
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                last_login_at timestamptz,
                password_changed_at timestamptz NOT NULL DEFAULT now(),
                \(SQLFragments.timestamps)
            )
            """,
            "CREATE UNIQUE INDEX users_email_lower_key ON users (lower(email))",
            SQLFragments.updatedAtTrigger("users"),
            """
            CREATE TABLE roles (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                key text NOT NULL UNIQUE CHECK (key IN ('superAdmin', 'contentEditor', 'publisher')),
                name text NOT NULL,
                description text NOT NULL
            )
            """,
            // Reference data required by RBAC (not learning content).
            """
            INSERT INTO roles (key, name, description) VALUES
                ('superAdmin', 'Super Admin', 'Everything, including managing admin users'),
                ('contentEditor', 'Content Editor', 'Create and edit drafts, upload assets, validate'),
                ('publisher', 'Reviewer / Publisher', 'Content editing plus verifying written forms, publishing and rollback')
            """,
            """
            CREATE TABLE user_roles (
                user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
                role_id uuid NOT NULL REFERENCES roles (id) ON DELETE RESTRICT,
                granted_at timestamptz NOT NULL DEFAULT now(),
                granted_by uuid REFERENCES users (id) ON DELETE SET NULL,
                PRIMARY KEY (user_id, role_id)
            )
            """,
            "CREATE INDEX user_roles_role_id_idx ON user_roles (role_id)",
            """
            CREATE TABLE installations (
                id uuid PRIMARY KEY,
                platform text NOT NULL CHECK (platform IN ('ios')),
                app_version text NOT NULL CHECK (char_length(app_version) BETWEEN 1 AND 32),
                created_at timestamptz NOT NULL DEFAULT now(),
                last_seen_at timestamptz NOT NULL DEFAULT now(),
                revoked_at timestamptz
            )
            """,
            """
            CREATE TABLE refresh_tokens (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                family_id uuid NOT NULL,
                user_id uuid REFERENCES users (id) ON DELETE CASCADE,
                installation_id uuid REFERENCES installations (id) ON DELETE CASCADE,
                token_hash text NOT NULL UNIQUE,
                issued_at timestamptz NOT NULL DEFAULT now(),
                expires_at timestamptz NOT NULL,
                used_at timestamptz,
                revoked_at timestamptz,
                revoked_reason text CHECK (revoked_reason IN ('rotated', 'reused', 'logout', 'passwordChanged', 'userDeactivated', 'admin')),
                replaced_by_id uuid REFERENCES refresh_tokens (id) ON DELETE SET NULL,
                user_agent text CHECK (char_length(user_agent) <= 512),
                CHECK (num_nonnulls(user_id, installation_id) = 1),
                CHECK (expires_at > issued_at),
                CHECK ((revoked_at IS NULL) = (revoked_reason IS NULL))
            )
            """,
            "CREATE INDEX refresh_tokens_family_id_idx ON refresh_tokens (family_id)",
            "CREATE INDEX refresh_tokens_user_id_idx ON refresh_tokens (user_id) WHERE user_id IS NOT NULL",
            "CREATE INDEX refresh_tokens_installation_id_idx ON refresh_tokens (installation_id) WHERE installation_id IS NOT NULL",
            "CREATE INDEX refresh_tokens_expires_at_idx ON refresh_tokens (expires_at)",
        ]
    }

    var down: [String] {
        ["DROP TABLE refresh_tokens", "DROP TABLE installations", "DROP TABLE user_roles", "DROP TABLE roles", "DROP TABLE users"]
    }
}
