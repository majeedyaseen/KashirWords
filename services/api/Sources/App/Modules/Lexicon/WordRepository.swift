import SQLKit

/// SQL for words and their written forms, translations, categories and images.
struct WordRepository {
    let sql: any SQLDatabase

    static let document: SQLQueryString = """
        jsonb_build_object(
            'id', words.id, 'legacyKey', words.legacy_key, 'schemaVersion', words.schema_version, 'status', words.status,
            'writtenForms', (SELECT coalesce(jsonb_agg(jsonb_build_object('script', f.script, 'value', f.value, 'verificationStatus', f.verification_status) ORDER BY f.script), '[]')
                             FROM word_written_forms f WHERE f.word_id = words.id),
            'translations', (SELECT coalesce(jsonb_agg(jsonb_build_object('language', t.language, 'value', t.value) ORDER BY t.sort_order), '[]')
                             FROM word_translations t WHERE t.word_id = words.id),
            'notes', words.notes,
            'categoryIds', (SELECT coalesce(jsonb_agg(c.category_id ORDER BY c.sort_order, c.category_id), '[]') FROM word_category_assignments c WHERE c.word_id = words.id),
            'audioAssetId', words.audio_asset_id,
            'imageAssetIds', (SELECT coalesce(jsonb_agg(i.asset_id ORDER BY i.sort_order), '[]') FROM word_image_assets i WHERE i.word_id = words.id),
            'primaryImageAssetId', words.primary_image_asset_id,
            'visual', CASE WHEN words.visual_kind IS NULL THEN NULL ELSE jsonb_build_object('kind', words.visual_kind, 'value', words.visual_value) END,
            'revision', words.revision, 'updatedAt', \(unsafeRaw: SQLText.timestamp("words.updated_at")))
        """

    struct Filter: Sendable {
        var query: String?
        var categoryID: EntityID?
        var status: ContentStatus?
    }

    func find(_ id: EntityID) async throws -> Word? {
        try await sql.documents(Word.self, "SELECT (\(Self.document))::text AS doc FROM words WHERE id = \(bind: id.uuid)").first
    }

    func page(_ filter: Filter, _ page: PageRequest) async throws -> Page<Word> {
        var conditions: SQLQueryString = "TRUE"
        if let query = filter.query {
            let pattern = SQLText.likePattern(containing: query)
            conditions += """
                 AND (EXISTS (SELECT 1 FROM word_translations t WHERE t.word_id = words.id AND t.normalized_value LIKE lower(\(bind: pattern)))
                   OR EXISTS (SELECT 1 FROM word_written_forms f WHERE f.word_id = words.id AND f.normalized_value LIKE lower(\(bind: pattern)))
                   OR lower(words.legacy_key) LIKE lower(\(bind: pattern)))
                """
        }
        if let id = filter.categoryID {
            conditions += " AND EXISTS (SELECT 1 FROM word_category_assignments c WHERE c.word_id = words.id AND c.category_id = \(bind: id.uuid))"
        }
        if let status = filter.status { conditions += " AND words.status = \(bind: status.rawValue)" }
        return try await sql.page(Word.self, page, orderedBy: "updated_at", from: "words", where: conditions, document: Self.document)
    }

    /// Words with this written form: same script, case-insensitive. `value` is already trimmed.
    func duplicates(script: Script, value: String, excluding id: EntityID?) async throws -> [DuplicateCheckResult.Match] {
        var conditions: SQLQueryString = "f.script = \(bind: script.rawValue) AND f.normalized_value = lower(\(bind: value))"
        if let id { conditions += " AND f.word_id <> \(bind: id.uuid)" }
        return try await sql.documents(DuplicateCheckResult.Match.self, """
            SELECT jsonb_build_object('wordId', w.id, 'script', f.script, 'value', f.value, 'status', w.status)::text AS doc
            FROM word_written_forms f JOIN words w ON w.id = f.word_id WHERE \(conditions) ORDER BY w.created_at, w.id
            """)
    }

    /// Creates or replaces a word's editable fields. On insert, `legacyKey` is stored too.
    func save(_ id: EntityID, _ input: WordInput, status: ContentStatus, isNew: Bool, legacyKey: String? = nil, userID: EntityID?) async throws {
        if isNew {
            try await sql.raw("""
                INSERT INTO words (id, legacy_key, status, notes, visual_kind, visual_value, audio_asset_id, primary_image_asset_id, created_by, updated_by)
                VALUES (\(bind: id.uuid), \(bind: legacyKey), \(bind: status.rawValue), \(bind: input.notes), \(bind: input.visual?.kind.rawValue), \(bind: input.visual?.value),
                        \(bind: input.audioAssetId?.uuid), \(bind: input.primaryImageAssetId?.uuid), \(bind: userID?.uuid), \(bind: userID?.uuid))
                """).run()
        } else {
            try await sql.raw("""
                UPDATE words SET status = \(bind: status.rawValue), notes = \(bind: input.notes), visual_kind = \(bind: input.visual?.kind.rawValue), visual_value = \(bind: input.visual?.value),
                    audio_asset_id = \(bind: input.audioAssetId?.uuid), primary_image_asset_id = \(bind: input.primaryImageAssetId?.uuid),
                    updated_by = \(bind: userID?.uuid), revision = revision + 1
                WHERE id = \(bind: id.uuid)
                """).run()
        }

        let forms = try CanonicalJSON.string(input.writtenForms)
        try await sql.raw("""
            DELETE FROM word_written_forms WHERE word_id = \(bind: id.uuid)
              AND script NOT IN (SELECT f->>'script' FROM jsonb_array_elements(\(bind: forms)::jsonb) f)
            """).run()
        // An unchanged verified form keeps who verified it and when.
        try await sql.raw("""
            INSERT INTO word_written_forms AS current (word_id, script, value, verification_status, verified_by, verified_at)
            SELECT \(bind: id.uuid), f->>'script', f->>'value', f->>'verificationStatus',
                   CASE WHEN f->>'verificationStatus' = 'verified' THEN \(bind: userID?.uuid)::uuid END,
                   CASE WHEN f->>'verificationStatus' = 'verified' THEN now() END
            FROM jsonb_array_elements(\(bind: forms)::jsonb) f
            ON CONFLICT (word_id, script) DO UPDATE SET
                value = excluded.value, verification_status = excluded.verification_status, verified_by = excluded.verified_by, verified_at = excluded.verified_at
            WHERE (current.value, current.verification_status) IS DISTINCT FROM (excluded.value, excluded.verification_status)
            """).run()

        try await sql.raw("DELETE FROM word_translations WHERE word_id = \(bind: id.uuid)").run()
        try await sql.raw("""
            INSERT INTO word_translations (word_id, language, value, sort_order)
            SELECT \(bind: id.uuid), t->>'language', t->>'value', n - 1
            FROM jsonb_array_elements(\(bind: try CanonicalJSON.string(input.translations))::jsonb) WITH ORDINALITY AS x(t, n)
            """).run()

        try await sql.raw("DELETE FROM word_category_assignments WHERE word_id = \(bind: id.uuid)").run()
        if !input.categoryIds.isEmpty {
            try await sql.raw("""
                INSERT INTO word_category_assignments (word_id, category_id, sort_order)
                SELECT \(bind: id.uuid), c::uuid, n - 1 FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(input.categoryIds))::jsonb) WITH ORDINALITY AS x(c, n)
                """).run()
        }
        try await sql.raw("DELETE FROM word_image_assets WHERE word_id = \(bind: id.uuid)").run()
        if let images = input.imageAssetIds, !images.isEmpty {
            try await sql.raw("""
                INSERT INTO word_image_assets (word_id, asset_id, sort_order)
                SELECT \(bind: id.uuid), a::uuid, n - 1 FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(images))::jsonb) WITH ORDINALITY AS x(a, n)
                """).run()
        }
    }
}
