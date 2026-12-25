import SQLKit
import Vapor

/// Contract `AuditEntityType`.
enum AuditEntityType: String, Codable, Sendable {
    case word, category, lesson, learningPath, asset, publication, user, rewardConfiguration, featureConfiguration, entitlementConfiguration
}

struct AuditEntry: Codable, Sendable {
    struct Actor: Codable, Sendable {
        var type: String
        @ExplicitNull var userId: EntityID?
        @ExplicitNull var email: String?
    }

    var id: EntityID
    var occurredAt: Date
    var actor: Actor
    var action: String
    var entityType: AuditEntityType
    @ExplicitNull var entityId: EntityID?
    @ExplicitNull var before: JSONValue?
    @ExplicitNull var after: JSONValue?
    @ExplicitNull var requestId: String?
}

/// Writes and reads the append-only audit trail. Always written in the same transaction as the
/// change it describes, so a change without an entry (or the reverse) cannot exist.
struct AuditLog {
    let sql: any SQLDatabase

    /// Records a change. For updates only the top-level fields that differ are kept.
    func record(
        _ action: String,
        _ entityType: AuditEntityType,
        id: EntityID?,
        before: (some Encodable)? = String?.none,
        after: (some Encodable)? = String?.none,
        context: ChangeContext
    ) async throws {
        var beforeJSON = try before.map { try JSONValue.from($0) }
        var afterJSON = try after.map { try JSONValue.from($0) }
        if let old = beforeJSON?.objectValue, let new = afterJSON?.objectValue {
            // `revision` and `updatedAt` always change and say nothing.
            let changed = Set(old.keys).union(new.keys).subtracting(["revision", "updatedAt"]).filter { old[$0] != new[$0] }
            beforeJSON = .object(old.filter { changed.contains($0.key) })
            afterJSON = .object(new.filter { changed.contains($0.key) })
        }

        let actorType: String, email: String?
        switch context.actor {
        case .user(let principal): (actorType, email) = ("user", principal.email)
        case .command: (actorType, email) = ("command", nil)
        }
        try await sql.raw("""
            INSERT INTO audit_logs (actor_type, actor_user_id, actor_email, action, entity_type, entity_id, before, after, request_id)
            VALUES (\(bind: actorType), \(bind: context.actor.userID?.uuid), \(bind: email), \(bind: action), \(bind: entityType.rawValue),
                    \(bind: id?.uuid), \(bind: try beforeJSON.map(CanonicalJSON.string))::jsonb, \(bind: try afterJSON.map(CanonicalJSON.string))::jsonb,
                    \(bind: context.requestID))
            """).run()
    }

    struct Filter: Sendable {
        var entityType: AuditEntityType?
        var entityID: EntityID?
        var actorID: EntityID?
    }

    /// Newest first.
    func page(_ filter: Filter, _ page: PageRequest) async throws -> Page<AuditEntry> {
        var conditions: SQLQueryString = "TRUE"
        if let type = filter.entityType { conditions += " AND entity_type = \(bind: type.rawValue)" }
        if let id = filter.entityID { conditions += " AND entity_id = \(bind: id.uuid)" }
        if let id = filter.actorID { conditions += " AND actor_user_id = \(bind: id.uuid)" }
        return try await sql.page(AuditEntry.self, page, orderedBy: "occurred_at", from: "audit_logs", where: conditions, document: """
            jsonb_build_object(
                'id', id, 'occurredAt', \(unsafeRaw: SQLText.timestamp("occurred_at")),
                'actor', jsonb_build_object('type', actor_type, 'userId', actor_user_id, 'email', actor_email),
                'action', action, 'entityType', entity_type, 'entityId', entity_id,
                'before', before, 'after', after, 'requestId', request_id)
            """)
    }
}

extension SQLDatabase {
    /// Keyset pagination, newest first by `column` then by ID. `column` and `table` are literals.
    func page<T: Codable & Sendable>(
        _ type: T.Type,
        _ page: PageRequest,
        orderedBy column: String,
        from table: String,
        where conditions: SQLQueryString,
        document: SQLQueryString
    ) async throws -> Page<T> {
        var conditions = conditions
        if let cursor = page.cursor {
            let position: SQLQueryString = "('epoch'::timestamptz + \(bind: Double(cursor.t)) * interval '1 microsecond')"
            conditions += " AND (\(unsafeRaw: column) < \(position) OR (\(unsafeRaw: column) = \(position) AND id > \(bind: cursor.id.uuid)))"
        }
        let rows = try await raw("""
            SELECT (\(document))::text AS doc, id AS cursor_id, \(unsafeRaw: SQLText.microseconds(column)) AS cursor_time
            FROM \(unsafeRaw: table) WHERE \(conditions)
            ORDER BY \(unsafeRaw: column) DESC, id LIMIT \(bind: page.limit + 1)
            """).all()
        let decoder = CanonicalJSON.decoder
        let items = try rows.prefix(page.limit).map { try decoder.decode(T.self, from: Data($0.decode(column: "doc", as: String.self).utf8)) }
        var next: String?
        if rows.count > page.limit {
            let last = rows[page.limit - 1]
            let id = EntityID(try last.decode(column: "cursor_id", as: UUID.self))
            next = PageCursor(t: try last.decode(column: "cursor_time", as: Int64.self), id: id).encoded
        }
        return Page(items: items, nextCursor: next)
    }
}

struct AuditLogController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.requiring(.readAuditLog).get("audit-log") { request async throws in
            let filter = AuditLog.Filter(
                entityType: try request.queryEnum("entityType", AuditEntityType.self),
                entityID: try request.queryID("entityId"),
                actorID: try request.queryID("actorId")
            )
            return try Response.json(try await AuditLog(sql: request.db.sql).page(filter, PageRequest(request)))
        }
    }
}
