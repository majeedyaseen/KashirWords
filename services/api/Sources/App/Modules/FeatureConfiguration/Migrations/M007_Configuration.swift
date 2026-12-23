/// Feature flags (contract FeatureFlags) and entitlements with their App Store products.
struct M007_Configuration: SQLMigration {
    let name = "v1.007-configuration"

    static let draftTables = ["feature_configurations", "entitlement_configurations", "entitlement_products"]

    var up: [String] {
        [
            """
            CREATE TABLE feature_configurations (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                key text NOT NULL UNIQUE CHECK (key ~ '^[a-zA-Z][a-zA-Z0-9]{0,63}$'),
                enabled boolean NOT NULL DEFAULT false,
                description text CHECK (char_length(description) <= 500),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps)
            )
            """,
            """
            CREATE TABLE entitlement_configurations (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                key text NOT NULL UNIQUE CHECK (key IN ('free', 'plus')),
                description text CHECK (char_length(description) <= 500),
                revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
                updated_by uuid REFERENCES users (id) ON DELETE SET NULL,
                \(SQLFragments.timestamps)
            )
            """,
            """
            CREATE TABLE entitlement_products (
                id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
                entitlement_id uuid NOT NULL REFERENCES entitlement_configurations (id) ON DELETE CASCADE,
                product_id text NOT NULL UNIQUE CHECK (char_length(product_id) BETWEEN 1 AND 255),
                display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 120),
                sort_order integer NOT NULL DEFAULT 0 CHECK (sort_order >= 0),
                \(SQLFragments.timestamps)
            )
            """,
            "CREATE INDEX entitlement_products_entitlement_id_idx ON entitlement_products (entitlement_id)",
        ]
        + Self.draftTables.map(SQLFragments.updatedAtTrigger)
        + Self.draftTables.map(SQLFragments.draftRevisionTrigger)
    }

    var down: [String] {
        ["DROP TABLE entitlement_products", "DROP TABLE entitlement_configurations", "DROP TABLE feature_configurations"]
    }
}
