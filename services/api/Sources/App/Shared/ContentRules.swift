import SQLKit

/// Contract `ContentStatus`.
enum ContentStatus: String, Codable, Sendable { case draft, published, archived }

/// Contract `EditableStatus`: `published` is set only by publishing.
enum EditableStatus: String, Codable, Sendable {
    case draft, archived

    /// The stored status after an edit. Omitting `status` makes the item a draft, except that an
    /// archived item stays archived: an unrelated edit must not silently bring it back.
    static func resolve(_ requested: EditableStatus?, current: ContentStatus?) -> ContentStatus {
        switch requested {
        case .archived: .archived
        case .draft: .draft
        case nil: current == .archived ? .archived : .draft
        }
    }
}

/// Checks that IDs in a request body exist and may be used.
struct ReferenceChecker {
    let sql: any SQLDatabase

    /// Adds `broken_reference` at `field[i]` for every ID without a row in `table`.
    func check(_ ids: [EntityID], in table: String, field: String, _ validator: inout Validator) async throws {
        let missing = try await sql.missingIDs(ids, in: table)
        for (index, id) in ids.enumerated() where missing.contains(id) {
            validator.fail("\(field)[\(index)]", "broken_reference", "No such item: \(id)")
        }
    }

    func check(_ id: EntityID?, in table: String, field: String, _ validator: inout Validator) async throws {
        guard let id else { return }
        if try await sql.missingIDs([id], in: table).contains(id) {
            validator.fail(field, "broken_reference", "No such item: \(id)")
        }
    }

    /// An asset must exist, be of the right kind and be `ready`. Assets the item already uses
    /// (`current`) may stay whatever their status, so unrelated edits are not blocked.
    func checkAssets(_ assets: [(id: EntityID, field: String)], kind: String, current: Set<EntityID>, _ validator: inout Validator) async throws {
        for asset in assets {
            guard let row = try await sql.raw("SELECT kind, status FROM assets WHERE id = \(bind: asset.id.uuid)").first() else {
                validator.fail(asset.field, "broken_reference", "No such asset: \(asset.id)")
                continue
            }
            if try row.decode(column: "kind", as: String.self) != kind {
                validator.fail(asset.field, "invalid_value", "This asset is not \(kind == "audio" ? "a recording" : "an image")")
            } else if try row.decode(column: "status", as: String.self) != "ready", !current.contains(asset.id) {
                validator.fail(asset.field, "invalid_value", "This asset has not finished uploading or cannot be used")
            }
        }
    }
}
