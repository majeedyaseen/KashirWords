import Fluent
import SQLKit
import Vapor

/// Business rules for draft words.
struct WordService {
    let database: any Database
    let context: ChangeContext

    func create(_ input: WordInput) async throws -> Word {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let input = try await validated(input, current: nil, sql)
            let id = EntityID.random()
            try await WordRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: nil), isNew: true, userID: context.actor.userID)
            let word = try await require(id, sql)
            try await AuditLog(sql: sql).record("word.created", .word, id: id, after: word, context: context)
            return word
        }
    }

    func update(_ id: EntityID, revision: Int, _ input: WordInput) async throws -> Word {
        try context.actor.require(.editContent)
        return try await database.draftTransaction { sql in
            let before = try await require(id, sql)
            guard before.revision == revision else { throw APIError.preconditionFailed() }
            let input = try await validated(input, current: before, sql)
            try await WordRepository(sql: sql).save(id, input, status: EditableStatus.resolve(input.status, current: before.status), isNew: false, userID: context.actor.userID)
            let after = try await require(id, sql)
            try await AuditLog(sql: sql).record("word.updated", .word, id: id, before: before, after: after, context: context)
            return after
        }
    }

    private func require(_ id: EntityID, _ sql: any SQLDatabase) async throws -> Word {
        guard let word = try await WordRepository(sql: sql).find(id) else { throw APIError.notFound() }
        return word
    }

    /// Cleans the text fields and checks every rule. Order: 422 (all problems at once), then 403 for
    /// verification, then 409 for duplicates.
    private func validated(_ original: WordInput, current: Word?, _ sql: any SQLDatabase) async throws -> WordInput {
        var input = original
        var validator = Validator()

        if input.writtenForms.count > 3 { validator.fail("writtenForms", "invalid_value", "At most one written form per script") }
        validator.unique(input.writtenForms.map(\.script), "writtenForms", "This script already has a written form")
        for index in input.writtenForms.indices {
            input.writtenForms[index].value = validator.text(input.writtenForms[index].value, "writtenForms[\(index)].value", max: 200)
        }

        if input.translations.isEmpty { validator.fail("translations", "required", "Add at least one translation") }
        for index in input.translations.indices {
            let path = "translations[\(index)]"
            input.translations[index].value = validator.text(input.translations[index].value, "\(path).value", max: 200)
            let language = input.translations[index].language
            if language.count > 35 || language.wholeMatch(of: /[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*/) == nil {
                validator.fail("\(path).language", "invalid_value", "Must be a language tag such as en")
            }
        }
        validator.unique(input.translations.map { [$0.language, $0.value.lowercased()] }, "translations", "This translation is listed twice")

        input.notes = validator.optionalText(input.notes, "notes", max: 2000)
        if let visual = input.visual { input.visual?.value = validator.text(visual.value, "visual.value", max: 32) }

        let images = input.imageAssetIds ?? []
        validator.unique(input.categoryIds, "categoryIds", "This category is listed twice")
        validator.unique(images, "imageAssetIds", "This image is listed twice")
        if let primary = input.primaryImageAssetId, !images.contains(primary) {
            validator.fail("primaryImageAssetId", "invalid_value", "Must be one of imageAssetIds")
        }

        let references = ReferenceChecker(sql: sql)
        try await references.check(input.categoryIds, in: "categories", field: "categoryIds", &validator)
        try await references.checkAssets(input.audioAssetId.map { [($0, "audioAssetId")] } ?? [], kind: "audio", current: Set([current?.audioAssetId].compactMap(\.self)), &validator)
        try await references.checkAssets(images.enumerated().map { ($1, "imageAssetIds[\($0)]") }, kind: "image", current: Set(current?.imageAssetIds ?? []), &validator)

        // `legacy` marks spellings that shipped in the released app. Learners see legacy forms without
        // review, so accepting it for new text would let an editor skip verification.
        for (index, form) in input.writtenForms.enumerated() where form.verificationStatus == .legacy && !Self.isUnchanged(form, in: current) {
            validator.fail("writtenForms[\(index)].verificationStatus", "invalid_value", "legacy is only for spellings imported from the original app")
        }
        try validator.throwIfInvalid()

        let newlyVerified = input.writtenForms.contains { $0.verificationStatus == .verified && !Self.isUnchanged($0, in: current) }
        if newlyVerified, !context.actor.can(.verifyWrittenForms) {
            throw APIError.forbidden("Only a publisher or super admin can mark a written form as verified")
        }

        var duplicates: [ValidationIssue] = []
        for (index, form) in input.writtenForms.enumerated() {
            for match in try await WordRepository(sql: sql).duplicates(script: form.script, value: form.value, excluding: current?.id) {
                duplicates.append(ValidationIssue(code: "duplicate_word", message: "Another word already has this written form", entityType: "word", entityId: match.wordId, field: "writtenForms[\(index)].value"))
            }
        }
        if !duplicates.isEmpty {
            throw APIError.conflict("Another word already has this written form", code: "duplicate_word", details: duplicates)
        }
        return input
    }

    private static func isUnchanged(_ form: WrittenForm, in current: Word?) -> Bool {
        current?.writtenForms.contains(form) ?? false
    }
}

struct WordController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let read = routes.requiring(.readContent).grouped("words")
        read.get { request async throws in
            let query = try request.queryValue("q")
            if let query, query.unicodeScalars.count > 200 { throw APIError.badRequest("q must be at most 200 characters") }
            let filter = WordRepository.Filter(
                query: query?.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping,
                categoryID: try request.queryID("categoryId"),
                status: try request.queryEnum("status", ContentStatus.self)
            )
            return try Response.json(try await WordRepository(sql: request.db.sql).page(filter, PageRequest(request)))
        }
        read.get("duplicates") { request async throws in
            guard let script = try request.queryEnum("script", Script.self) else { throw APIError.badRequest("Query parameter script is required") }
            let value = try request.queryValue("value")?.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping ?? ""
            guard (1...200).contains(value.unicodeScalars.count) else { throw APIError.badRequest("Query parameter value must have 1 to 200 characters") }
            let matches = try await WordRepository(sql: request.db.sql).duplicates(script: script, value: value, excluding: request.queryID("excludeId"))
            return try Response.json(DuplicateCheckResult(duplicates: matches))
        }
        read.get(":id") { request async throws in
            guard let word = try await WordRepository(sql: request.db.sql).find(request.entityID()) else { throw APIError.notFound() }
            return try Response.json(word)
        }

        let edit = routes.requiring(.editContent).grouped("words")
        edit.post { request async throws in
            let service = WordService(database: request.db, context: try request.changeContext)
            return try Response.json(try await service.create(request.jsonBody(WordInput.self)), status: .created)
        }
        edit.patch(":id") { request async throws in
            let service = WordService(database: request.db, context: try request.changeContext)
            let id = try request.entityID(), revision = try request.ifMatchRevision()
            return try Response.json(try await service.update(id, revision: revision, request.jsonBody(WordInput.self)))
        }
    }
}
