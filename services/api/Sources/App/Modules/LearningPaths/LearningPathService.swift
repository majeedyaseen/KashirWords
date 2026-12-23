import Fluent
import SQLKit
import Vapor

/// Contract `LearningPathUnit`.
struct LearningPathUnit: Codable, Sendable {
    var id: EntityID
    @ExplicitNull var legacyKey: String?
    var title: String
    var categoryId: EntityID
    @ExplicitNull var locationKey: String?
    var lessonIds: [EntityID]
    var sortOrder: Int
}

/// Contract `LearningPath`.
struct LearningPath: Codable, Sendable, Revisioned {
    var id: EntityID
    @ExplicitNull var legacyKey: String?
    var title: String
    var units: [LearningPathUnit]
    var status: ContentStatus
    var revision: Int
}

/// Contract `LearningPathInput`.
struct LearningPathInput: Codable, Sendable {
    struct Unit: Codable, Sendable {
        var id: EntityID?
        var title: String
        var categoryId: EntityID
        var locationKey: String?
        var lessonIds: [EntityID]
    }
    var title: String
    var status: EditableStatus?
    var units: [Unit]
}

struct LearningPathRepository {
    let sql: any SQLDatabase

    static let document: SQLQueryString = """
        jsonb_build_object(
            'id', p.id, 'legacyKey', p.legacy_key, 'title', p.title, 'status', p.status, 'revision', p.revision,
            'units', (SELECT coalesce(jsonb_agg(jsonb_build_object(
                          'id', u.id, 'legacyKey', u.legacy_key, 'title', u.title, 'categoryId', u.category_id, 'locationKey', u.location_key, 'sortOrder', u.sort_order,
                          'lessonIds', (SELECT coalesce(jsonb_agg(l.id ORDER BY l.unit_sort_order), '[]') FROM lessons l WHERE l.unit_id = u.id)) ORDER BY u.sort_order), '[]')
                      FROM learning_path_units u WHERE u.learning_path_id = p.id))
        """

    func all() async throws -> [LearningPath] {
        try await sql.documents(LearningPath.self, "SELECT (\(Self.document))::text AS doc FROM learning_paths p ORDER BY p.created_at, p.id")
    }

    func find(_ id: EntityID) async throws -> LearningPath? {
        try await sql.documents(LearningPath.self, "SELECT (\(Self.document))::text AS doc FROM learning_paths p WHERE p.id = \(bind: id.uuid)").first
    }

    /// Stores the path, replaces its units and places the lessons. Every unit must have an ID here.
    func save(_ id: EntityID, _ input: LearningPathInput, status: ContentStatus, isNew: Bool, legacyKey: String? = nil, unitLegacyKeys: [EntityID: String] = [:], userID: EntityID?) async throws {
        if isNew {
            try await sql.raw("""
                INSERT INTO learning_paths (id, legacy_key, title, status, created_by, updated_by)
                VALUES (\(bind: id.uuid), \(bind: legacyKey), \(bind: input.title), \(bind: status.rawValue), \(bind: userID?.uuid), \(bind: userID?.uuid))
                """).run()
        } else {
            try await sql.raw("""
                UPDATE learning_paths SET title = \(bind: input.title), status = \(bind: status.rawValue), updated_by = \(bind: userID?.uuid), revision = revision + 1 WHERE id = \(bind: id.uuid)
                """).run()
        }

        struct Row: Encodable { var id: EntityID; var legacyKey: String?; var title: String; var categoryId: EntityID; var locationKey: String?; var lessonIds: [EntityID] }
        let rows = input.units.map { unit in
            Row(id: unit.id!, legacyKey: unitLegacyKeys[unit.id!], title: unit.title, categoryId: unit.categoryId, locationKey: unit.locationKey, lessonIds: unit.lessonIds)
        }
        let units = try CanonicalJSON.string(rows)
        // Lessons leave their unit first; removing the unit alone would keep a stale position.
        try await sql.raw("""
            UPDATE lessons SET unit_id = NULL, unit_sort_order = NULL
            WHERE unit_id IN (SELECT id FROM learning_path_units WHERE learning_path_id = \(bind: id.uuid))
              AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(\(bind: units)::jsonb) u, jsonb_array_elements_text(u->'lessonIds') AS x(lesson) WHERE x.lesson::uuid = lessons.id)
            """).run()
        try await sql.raw("""
            INSERT INTO learning_path_units (id, learning_path_id, legacy_key, title, category_id, location_key, sort_order)
            SELECT (u->>'id')::uuid, \(bind: id.uuid), u->>'legacyKey', u->>'title', (u->>'categoryId')::uuid, u->>'locationKey', n - 1
            FROM jsonb_array_elements(\(bind: units)::jsonb) WITH ORDINALITY AS x(u, n)
            ON CONFLICT (id) DO UPDATE SET title = excluded.title, category_id = excluded.category_id, location_key = excluded.location_key, sort_order = excluded.sort_order
            """).run()
        try await sql.raw("""
            UPDATE lessons SET unit_id = (p.u->>'id')::uuid, unit_sort_order = p.n - 1
            FROM (SELECT u, x.lesson::uuid AS lesson_id, x.n FROM jsonb_array_elements(\(bind: units)::jsonb) u,
                         jsonb_array_elements_text(u->'lessonIds') WITH ORDINALITY AS x(lesson, n)) p
            WHERE lessons.id = p.lesson_id AND (lessons.unit_id, lessons.unit_sort_order) IS DISTINCT FROM ((p.u->>'id')::uuid, p.n - 1)
            """).run()
        try await sql.raw("""
            DELETE FROM learning_path_units WHERE learning_path_id = \(bind: id.uuid)
              AND id NOT IN (SELECT (u->>'id')::uuid FROM jsonb_array_elements(\(bind: units)::jsonb) u)
            """).run()
    }
}

struct LearningPathService {
    let database: any Database
    let context: ChangeContext

    static let maximumUnits = 200

    func create(_ input: LearningPathInput) async throws -> LearningPath {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let id = EntityID.random()
            let input = try await validated(input, pathID: id, current: nil, sql)
            try await LearningPathRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: nil), isNew: true, userID: context.actor.userID)
            let path = try await require(id, sql)
            try await AuditLog(sql: sql).record("learningPath.created", .learningPath, id: id, after: path, context: context)
            return path
        }
    }

    func replace(_ id: EntityID, revision: Int, _ input: LearningPathInput) async throws -> LearningPath {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let before = try await require(id, sql)
            guard before.revision == revision else { throw APIError.preconditionFailed() }
            let input = try await validated(input, pathID: id, current: before, sql)
            try await LearningPathRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: before.status), isNew: false, userID: context.actor.userID)
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("learningPath.updated", .learningPath, id: id, before: before, after: after, context: context)
            return after
        }
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> LearningPath {
        guard let path = try await LearningPathRepository(sql: sql).find(id) else { throw APIError.notFound() }
        return path
    }

    /// Checks the input and gives new units an ID.
    private func validated(_ original: LearningPathInput, pathID: EntityID, current: LearningPath?, _ sql: any SQLDatabase) async throws -> LearningPathInput {
        var input = original
        var validator = Validator()
        input.title = validator.text(input.title, "title", max: 120)
        if input.units.count > Self.maximumUnits { validator.fail("units", "too_long", "At most \(Self.maximumUnits) units") }

        let ownUnits = Set(current?.units.map(\.id) ?? [])
        let references = ReferenceChecker(sql: sql)
        var seenUnits = Set<EntityID>(), seenLessons = Set<EntityID>()
        for index in input.units.indices {
            let path = "units[\(index)]"
            input.units[index].title = validator.text(input.units[index].title, "\(path).title", max: 120)
            input.units[index].locationKey = validator.optionalText(input.units[index].locationKey, "\(path).locationKey", max: 64)
            if let id = input.units[index].id {
                if !ownUnits.contains(id) {
                    validator.fail("\(path).id", "broken_reference", "This learning path has no such unit")
                } else if !seenUnits.insert(id).inserted {
                    validator.fail("\(path).id", "invalid_value", "This unit is listed twice")
                }
            } else {
                input.units[index].id = .random()
            }
            try await references.check(input.units[index].categoryId, in: "categories", field: "\(path).categoryId", &validator)
            let lessons = input.units[index].lessonIds
            try await references.check(lessons, in: "lessons", field: "\(path).lessonIds", &validator)
            for (position, lesson) in lessons.enumerated() where !seenLessons.insert(lesson).inserted {
                validator.fail("\(path).lessonIds[\(position)]", "invalid_value", "This lesson is already in the learning path")
            }
            for (position, lesson) in lessons.enumerated() where try await sql.exists("""
                FROM lessons l JOIN learning_path_units u ON u.id = l.unit_id WHERE l.id = \(bind: lesson.uuid) AND u.learning_path_id <> \(bind: pathID.uuid)
                """) {
                validator.fail("\(path).lessonIds[\(position)]", "invalid_value", "This lesson belongs to another learning path")
            }
        }
        try validator.throwIfInvalid()
        return input
    }
}

struct LearningPathController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let read = routes.requiring(.readContent).grouped("learning-paths")
        read.get { request async throws in try Response.json(try await LearningPathRepository(sql: request.db.sql).all()) }
        read.get(":id") { request async throws in
            guard let path = try await LearningPathRepository(sql: request.db.sql).find(request.entityID()) else { throw APIError.notFound() }
            return try Response.json(path)
        }

        let edit = routes.requiring(.editContent).grouped("learning-paths")
        edit.post { request async throws in
            let service = LearningPathService(database: request.db, context: try request.changeContext)
            return try Response.json(try await service.create(request.jsonBody(LearningPathInput.self)), status: .created)
        }
        edit.put(":id") { request async throws in
            let service = LearningPathService(database: request.db, context: try request.changeContext)
            let id = try request.entityID(), revision = try request.ifMatchRevision()
            return try Response.json(try await service.replace(id, revision: revision, request.jsonBody(LearningPathInput.self)))
        }
    }
}
