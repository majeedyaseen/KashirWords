import Fluent
import SQLKit
import Vapor

enum Difficulty: String, Codable, Sendable { case beginner, intermediate, advanced }
enum LearningMode: String, Codable, Sendable { case pictures, words }
enum Entitlement: String, Codable, Sendable { case free, plus }

/// Contract `ExerciseStep`. Optional settings are omitted when not set.
struct ExerciseStep: Codable, Equatable, Sendable {
    var type: ExerciseType
    var questionCount: Int
    var difficulty: Difficulty
    var answerChoiceCount: Int?
    var modes: [LearningMode]?
    var config: [String: JSONValue]?
}

/// Contract `Lesson`.
struct Lesson: Codable, Sendable, Revisioned {
    var id: EntityID
    @ExplicitNull var legacyKey: String?
    var title: String
    @ExplicitNull var categoryId: EntityID?
    var wordIds: [EntityID]
    var exerciseSequence: [ExerciseStep]
    @ExplicitNull var rewardConfigurationId: EntityID?
    var entitlement: Entitlement
    var status: ContentStatus
    var revision: Int
    var updatedAt: Date
}

/// Contract `LessonInput`.
struct LessonInput: Codable, Sendable {
    var title: String
    var categoryId: EntityID?
    var wordIds: [EntityID]
    var exerciseSequence: [ExerciseStep]
    var rewardConfigurationId: EntityID?
    var entitlement: Entitlement?
    var status: EditableStatus?
}

struct LessonRepository {
    let sql: any SQLDatabase

    static let document: SQLQueryString = """
        jsonb_build_object(
            'id', l.id, 'legacyKey', l.legacy_key, 'title', l.title, 'categoryId', l.category_id,
            'wordIds', (SELECT coalesce(jsonb_agg(w.word_id ORDER BY w.sort_order), '[]') FROM lesson_words w WHERE w.lesson_id = l.id),
            'exerciseSequence', (
                SELECT coalesce(jsonb_agg(
                    jsonb_build_object('type', e.exercise_type, 'questionCount', e.question_count, 'difficulty', e.difficulty, 'config', c.config)
                    || CASE WHEN e.answer_choice_count IS NULL THEN '{}' ELSE jsonb_build_object('answerChoiceCount', e.answer_choice_count) END
                    || CASE WHEN e.modes = '{}' THEN '{}' ELSE jsonb_build_object('modes', to_jsonb(e.modes)) END
                    ORDER BY e.sort_order), '[]')
                FROM exercises e JOIN exercise_configurations c ON c.id = e.configuration_id WHERE e.lesson_id = l.id),
            'rewardConfigurationId', l.reward_configuration_id, 'entitlement', l.entitlement, 'status', l.status,
            'revision', l.revision, 'updatedAt', \(unsafeRaw: SQLText.timestamp("l.updated_at")))
        """

    func find(_ id: EntityID) async throws -> Lesson? {
        try await sql.documents(Lesson.self, "SELECT (\(Self.document))::text AS doc FROM lessons l WHERE l.id = \(bind: id.uuid)").first
    }

    /// In learning order: by category position, then position in the unit; unplaced lessons last.
    func all(categoryID: EntityID?, status: ContentStatus?) async throws -> [Lesson] {
        var conditions: SQLQueryString = "TRUE"
        if let categoryID { conditions += " AND l.category_id = \(bind: categoryID.uuid)" }
        if let status { conditions += " AND l.status = \(bind: status.rawValue)" }
        return try await sql.documents(Lesson.self, """
            SELECT (\(Self.document))::text AS doc FROM lessons l LEFT JOIN categories cat ON cat.id = l.category_id
            WHERE \(conditions) ORDER BY cat.sort_order NULLS LAST, l.unit_sort_order NULLS LAST, l.created_at, l.id
            """)
    }

    func save(_ id: EntityID, _ input: LessonInput, status: ContentStatus, isNew: Bool, legacyKey: String? = nil, userID: EntityID?) async throws {
        let entitlement = (input.entitlement ?? .free).rawValue
        if isNew {
            try await sql.raw("""
                INSERT INTO lessons (id, legacy_key, title, category_id, reward_configuration_id, entitlement, status, created_by, updated_by)
                VALUES (\(bind: id.uuid), \(bind: legacyKey), \(bind: input.title), \(bind: input.categoryId?.uuid), \(bind: input.rewardConfigurationId?.uuid),
                        \(bind: entitlement), \(bind: status.rawValue), \(bind: userID?.uuid), \(bind: userID?.uuid))
                """).run()
        } else {
            try await sql.raw("""
                UPDATE lessons SET title = \(bind: input.title), category_id = \(bind: input.categoryId?.uuid), reward_configuration_id = \(bind: input.rewardConfigurationId?.uuid),
                    entitlement = \(bind: entitlement), status = \(bind: status.rawValue), updated_by = \(bind: userID?.uuid), revision = revision + 1
                WHERE id = \(bind: id.uuid)
                """).run()
            try await sql.raw("DELETE FROM lesson_words WHERE lesson_id = \(bind: id.uuid)").run()
            try await sql.raw("DELETE FROM exercises WHERE lesson_id = \(bind: id.uuid)").run()
        }
        try await sql.raw("""
            INSERT INTO lesson_words (lesson_id, word_id, sort_order)
            SELECT \(bind: id.uuid), w::uuid, n - 1 FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(input.wordIds))::jsonb) WITH ORDINALITY AS x(w, n)
            """).run()
        for (index, step) in input.exerciseSequence.enumerated() {
            let config = step.config ?? [:]
            let hash = try CanonicalJSON.sha256(config)
            // Identical configurations are stored once.
            try await sql.raw("""
                INSERT INTO exercise_configurations (exercise_type, schema_version, config, config_sha256)
                VALUES (\(bind: step.type.rawValue), 1, \(bind: try CanonicalJSON.string(config))::jsonb, \(bind: hash)) ON CONFLICT DO NOTHING
                """).run()
            try await sql.raw("""
                INSERT INTO exercises (lesson_id, sort_order, exercise_type, question_count, difficulty, answer_choice_count, modes, configuration_id)
                SELECT \(bind: id.uuid), \(bind: index), \(bind: step.type.rawValue), \(bind: step.questionCount), \(bind: step.difficulty.rawValue), \(bind: step.answerChoiceCount),
                       ARRAY(SELECT jsonb_array_elements_text(\(bind: try CanonicalJSON.string(step.modes ?? []))::jsonb)), c.id
                FROM exercise_configurations c
                WHERE c.exercise_type = \(bind: step.type.rawValue) AND c.schema_version = 1 AND c.config_sha256 = \(bind: hash)
                """).run()
        }
    }
}

struct LessonService {
    let database: any Database
    let context: ChangeContext

    static let maximumSteps = 50
    static let maximumWords = 200

    func create(_ input: LessonInput) async throws -> Lesson {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let input = try await validated(input, sql)
            let id = EntityID.random()
            try await LessonRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: nil), isNew: true, userID: context.actor.userID)
            let lesson = try await require(id, sql)
            try await AuditLog(sql: sql).record("lesson.created", .lesson, id: id, after: lesson, context: context)
            return lesson
        }
    }

    func update(_ id: EntityID, revision: Int, _ input: LessonInput) async throws -> Lesson {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let before = try await require(id, sql)
            guard before.revision == revision else { throw APIError.preconditionFailed() }
            let input = try await validated(input, sql)
            try await LessonRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: before.status), isNew: false, userID: context.actor.userID)
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("lesson.updated", .lesson, id: id, before: before, after: after, context: context)
            return after
        }
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> Lesson {
        guard let lesson = try await LessonRepository(sql: sql).find(id) else { throw APIError.notFound() }
        return lesson
    }

    private func validated(_ original: LessonInput, _ sql: any SQLDatabase) async throws -> LessonInput {
        var input = original
        var validator = Validator()
        input.title = validator.text(input.title, "title", max: 120)
        if input.wordIds.isEmpty { validator.fail("wordIds", "required", "Add at least one word") }
        if input.wordIds.count > Self.maximumWords { validator.fail("wordIds", "too_long", "At most \(Self.maximumWords) words") }
        validator.unique(input.wordIds, "wordIds", "This word is listed twice")
        if input.exerciseSequence.count > Self.maximumSteps { validator.fail("exerciseSequence", "too_long", "At most \(Self.maximumSteps) exercises") }

        let references = ReferenceChecker(sql: sql)
        for (index, step) in input.exerciseSequence.enumerated() {
            let path = "exerciseSequence[\(index)]"
            validator.range(step.questionCount, "\(path).questionCount", 1...20)
            if let choices = step.answerChoiceCount { validator.range(choices, "\(path).answerChoiceCount", 2...6) }
            validator.unique(step.modes ?? [], "\(path).modes", "This mode is listed twice")
            ExerciseConfigRule.validate(step.config ?? [:], for: step.type, field: "\(path).config", &validator)
            if case .array(let values)? = step.config?["sourceLessonIds"] {
                let ids = values.compactMap { value -> EntityID? in if case .string(let text) = value { EntityID(text) } else { nil } }
                try await references.check(ids, in: "lessons", field: "\(path).config.sourceLessonIds", &validator)
            }
        }
        try await references.check(input.wordIds, in: "words", field: "wordIds", &validator)
        try await references.check(input.categoryId, in: "categories", field: "categoryId", &validator)
        try await references.check(input.rewardConfigurationId, in: "reward_configurations", field: "rewardConfigurationId", &validator)
        try validator.throwIfInvalid()
        return input
    }
}

struct LessonController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let read = routes.requiring(.readContent).grouped("lessons")
        read.get { request async throws in
            let category = try request.queryID("categoryId"), status = try request.queryEnum("status", ContentStatus.self)
            return try Response.json(try await LessonRepository(sql: request.db.sql).all(categoryID: category, status: status))
        }
        read.get(":id") { request async throws in
            guard let lesson = try await LessonRepository(sql: request.db.sql).find(request.entityID()) else { throw APIError.notFound() }
            return try Response.json(lesson)
        }

        let edit = routes.requiring(.editContent).grouped("lessons")
        edit.post { request async throws in
            let service = LessonService(database: request.db, context: try request.changeContext)
            return try Response.json(try await service.create(request.jsonBody(LessonInput.self)), status: .created)
        }
        edit.patch(":id") { request async throws in
            let service = LessonService(database: request.db, context: try request.changeContext)
            let id = try request.entityID(), revision = try request.ifMatchRevision()
            return try Response.json(try await service.update(id, revision: revision, request.jsonBody(LessonInput.self)))
        }
    }
}
