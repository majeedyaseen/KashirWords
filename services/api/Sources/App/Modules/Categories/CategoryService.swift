import Fluent
import SQLKit
import Vapor

/// Contract `Category`.
struct Category: Codable, Sendable, Revisioned {
    var id: EntityID
    @ExplicitNull var legacyKey: String?
    var title: String
    @ExplicitNull var description: String?
    @ExplicitNull var themeKey: String?
    @ExplicitNull var illustrationAssetId: EntityID?
    var sortOrder: Int
    var status: ContentStatus
    var revision: Int
}

/// Contract `CategoryInput`.
struct CategoryInput: Codable, Sendable {
    var title: String
    var description: String?
    var themeKey: String?
    var illustrationAssetId: EntityID?
    var sortOrder: Int
    var status: EditableStatus?
}

struct CategoryRepository {
    let sql: any SQLDatabase

    static let document: SQLQueryString = """
        jsonb_build_object('id', id, 'legacyKey', legacy_key, 'title', title, 'description', description, 'themeKey', theme_key,
            'illustrationAssetId', illustration_asset_id, 'sortOrder', sort_order, 'status', status, 'revision', revision)
        """

    func all() async throws -> [Category] {
        try await sql.documents(Category.self, "SELECT (\(Self.document))::text AS doc FROM categories ORDER BY sort_order")
    }

    func find(_ id: EntityID) async throws -> Category? {
        try await sql.documents(Category.self, "SELECT (\(Self.document))::text AS doc FROM categories WHERE id = \(bind: id.uuid)").first
    }

    func insert(_ id: EntityID, _ input: CategoryInput, status: ContentStatus, legacyKey: String? = nil, userID: EntityID?) async throws {
        try await sql.raw("""
            INSERT INTO categories (id, legacy_key, title, description, theme_key, illustration_asset_id, sort_order, status, created_by, updated_by)
            VALUES (\(bind: id.uuid), \(bind: legacyKey), \(bind: input.title), \(bind: input.description), \(bind: input.themeKey), \(bind: input.illustrationAssetId?.uuid),
                    \(bind: input.sortOrder), \(bind: status.rawValue), \(bind: userID?.uuid), \(bind: userID?.uuid))
            """).run()
    }

    func update(_ id: EntityID, _ input: CategoryInput, status: ContentStatus, userID: EntityID?) async throws {
        try await sql.raw("""
            UPDATE categories SET title = \(bind: input.title), description = \(bind: input.description), theme_key = \(bind: input.themeKey),
                illustration_asset_id = \(bind: input.illustrationAssetId?.uuid), sort_order = \(bind: input.sortOrder), status = \(bind: status.rawValue),
                updated_by = \(bind: userID?.uuid), revision = revision + 1
            WHERE id = \(bind: id.uuid)
            """).run()
    }
}

struct CategoryService {
    let database: any Database
    let context: ChangeContext

    func create(_ input: CategoryInput) async throws -> Category {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let input = try await validated(input, current: nil, sql)
            let id = EntityID.random()
            try await CategoryRepository(sql: sql).insert(id, input, status: EditableStatus.resolve(input.status, current: nil), userID: context.actor.userID)
            let category = try await require(id, sql)
            try await AuditLog(sql: sql).record("category.created", .category, id: id, after: category, context: context)
            return category
        }
    }

    func update(_ id: EntityID, revision: Int, _ input: CategoryInput) async throws -> Category {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let before = try await require(id, sql)
            guard before.revision == revision else { throw APIError.preconditionFailed() }
            let input = try await validated(input, current: before, sql)
            try await CategoryRepository(sql: sql).update(id, input, status: EditableStatus.resolve(input.status, current: before.status), userID: context.actor.userID)
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("category.updated", .category, id: id, before: before, after: after, context: context)
            return after
        }
    }

    /// Sets the order of all categories. Only categories whose position changes get a new revision.
    func reorder(_ ids: [EntityID]) async throws -> [Category] {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let repository = CategoryRepository(sql: sql)
            let before = try await repository.all()
            var validator = Validator()
            validator.unique(ids, "categoryIds", "This category is listed twice")
            let known = Set(before.map(\.id))
            for (index, id) in ids.enumerated() where !known.contains(id) {
                validator.fail("categoryIds[\(index)]", "broken_reference", "No such category: \(id)")
            }
            try validator.throwIfInvalid()
            guard ids.count == before.count else {
                throw APIError.conflict("The list of categories has changed. Reload it and try again.")
            }
            try await sql.raw("""
                UPDATE categories c SET sort_order = x.n - 1, revision = c.revision + 1, updated_by = \(bind: context.actor.userID?.uuid),
                    status = CASE WHEN c.status = 'archived' THEN 'archived' ELSE 'draft' END
                FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(ids))::jsonb) WITH ORDINALITY AS x(id, n)
                WHERE c.id = x.id::uuid AND c.sort_order <> x.n - 1
                """).run()
            let after = try await repository.all()
            if before.map(\.id) != after.map(\.id) {
                try await AuditLog(sql: sql).record(
                    "category.reordered", .category, id: nil,
                    before: ["categoryIds": before.map(\.id)], after: ["categoryIds": after.map(\.id)], context: context
                )
            }
            return after
        }
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> Category {
        guard let category = try await CategoryRepository(sql: sql).find(id) else { throw APIError.notFound() }
        return category
    }

    private func validated(_ original: CategoryInput, current: Category?, _ sql: any SQLDatabase) async throws -> CategoryInput {
        var input = original
        var validator = Validator()
        input.title = validator.text(input.title, "title", max: 120)
        input.description = validator.optionalText(input.description, "description", max: 2000)
        input.themeKey = validator.optionalText(input.themeKey, "themeKey", max: 64)
        validator.range(input.sortOrder, "sortOrder", 0...1_000_000)
        try await ReferenceChecker(sql: sql).checkAssets(
            input.illustrationAssetId.map { [($0, "illustrationAssetId")] } ?? [], kind: "image",
            current: Set([current?.illustrationAssetId].compactMap(\.self)), &validator
        )
        try validator.throwIfInvalid()
        let taken = try await sql.raw("SELECT id FROM categories WHERE sort_order = \(bind: input.sortOrder)").first().map { EntityID(try $0.decode(column: "id", as: UUID.self)) }
        if let taken, taken != current?.id {
            throw APIError.conflict("Another category already has this position", details: [
                ValidationIssue(code: "invalid_value", message: "Another category already has this position", entityType: "category", entityId: taken, field: "sortOrder"),
            ])
        }
        return input
    }
}

struct CategoryController: RouteCollection {
    struct ReorderRequest: Decodable { var categoryIds: [EntityID] }

    func boot(routes: any RoutesBuilder) throws {
        let read = routes.requiring(.readContent).grouped("categories")
        read.get { request async throws in try Response.json(try await CategoryRepository(sql: request.db.sql).all()) }
        read.get(":id") { request async throws in
            guard let category = try await CategoryRepository(sql: request.db.sql).find(request.entityID()) else { throw APIError.notFound() }
            return try Response.json(category)
        }

        let edit = routes.requiring(.editContent).grouped("categories")
        edit.post { request async throws in
            try Response.json(try await service(request).create(request.jsonBody(CategoryInput.self)), status: .created)
        }
        edit.post("reorder") { request async throws in
            try Response.json(try await service(request).reorder(request.jsonBody(ReorderRequest.self).categoryIds))
        }
        edit.patch(":id") { request async throws in
            let id = try request.entityID(), revision = try request.ifMatchRevision()
            return try Response.json(try await service(request).update(id, revision: revision, request.jsonBody(CategoryInput.self)))
        }
    }

    private func service(_ request: Request) throws -> CategoryService {
        CategoryService(database: request.db, context: try request.changeContext)
    }
}
