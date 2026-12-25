import Fluent
import SQLKit
import Vapor

/// Contract `ProgressEventResult`.
struct ProgressEventResult: Codable, Sendable {
    enum Status: String, Codable, Sendable { case accepted, duplicate, rejected }
    var eventId: EntityID
    var status: Status
    var reason: ProgressRejection?
    var xpAwarded: Int?
}

/// Contract `ProgressSnapshot`.
struct ProgressSnapshot: Codable, Sendable {
    struct Lesson: Codable, Sendable {
        var lessonId: EntityID
        var bestStars: Int
        var bestAccuracy: Double
        var completedCount: Int
        @ExplicitNull var lastCompletedAt: Date?
    }
    var totalXp: Int
    var currentStreakDays: Int
    @ExplicitNull var lastActiveDate: LocalDay?
    var lessons: [Lesson]
    var achievementKeys: [String]
    @ExplicitNull var lastEventReceivedAt: Date?
}

/// Contract `ProgressSyncResponse`.
struct ProgressSyncResponse: Codable, Sendable {
    var results: [ProgressEventResult]
    var snapshot: ProgressSnapshot
}

struct ProgressRepository {
    let sql: any SQLDatabase
    let installationID: EntityID

    func snapshot() async throws -> ProgressSnapshot {
        let document: SQLQueryString = """
            SELECT jsonb_build_object(
                'totalXp', coalesce(p.total_xp, 0),
                -- 0 once the streak is over in every time zone: a day behind UTC, plus one rest day.
                'currentStreakDays', CASE WHEN p.last_active_date >= (now() AT TIME ZONE 'UTC')::date - 3 THEN p.current_streak_days ELSE 0 END,
                'lastActiveDate', p.last_active_date,
                'lessons', coalesce((SELECT jsonb_agg(jsonb_build_object('lessonId', l.lesson_id, 'bestStars', l.best_stars, 'bestAccuracy', l.best_accuracy,
                    'completedCount', l.completed_count, 'lastCompletedAt', \(unsafeRaw: SQLText.timestamp("l.last_completed_at"))) ORDER BY l.lesson_id)
                    FROM lesson_progress l WHERE l.installation_id = i.id), '[]'),
                'achievementKeys', coalesce((SELECT jsonb_agg(a.achievement_key ORDER BY a.unlocked_at, a.achievement_key)
                    FROM installation_achievements a WHERE a.installation_id = i.id), '[]'),
                'lastEventReceivedAt', \(unsafeRaw: SQLText.timestamp("p.last_event_received_at"))
            )::text AS doc
            FROM installations i LEFT JOIN installation_progress p ON p.installation_id = i.id WHERE i.id = \(bind: installationID.uuid)
            """
        guard let snapshot = try await sql.documents(ProgressSnapshot.self, document).first else { throw APIError.unauthorized() }
        return snapshot
    }

    /// Creates the installation's row if needed and locks it: one sync at a time per installation, so
    /// two simultaneous retries cannot both award XP.
    func lock() async throws -> Int {
        try await sql.raw("INSERT INTO installation_progress (installation_id) VALUES (\(bind: installationID.uuid)) ON CONFLICT DO NOTHING").run()
        return try await sql.integer("SELECT total_xp AS value FROM installation_progress WHERE installation_id = \(bind: installationID.uuid) FOR UPDATE")
    }

    /// Which of `ids` are stored already, and whether they belong to this installation.
    func stored(_ ids: Set<EntityID>) async throws -> [EntityID: Bool] {
        let rows = try await sql.raw("""
            SELECT event_id, installation_id = \(bind: installationID.uuid) AS own FROM progress_events
            WHERE event_id IN (SELECT value::uuid FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(ids.sorted { $0.description < $1.description }))::jsonb))
            """).all()
        return Dictionary(uniqueKeysWithValues: try rows.map { (EntityID(try $0.decode(column: "event_id", as: UUID.self)), try $0.decode(column: "own", as: Bool.self)) })
    }

    func state(totalXP: Int, onceKeys: Set<String>) async throws -> ProgressState {
        let lessons = try await sql.documents(LessonProgress.self, """
            SELECT jsonb_build_object('lessonID', lesson_id, 'bestStars', best_stars, 'bestAccuracy', best_accuracy, 'completedCount', completed_count, 'xpEarned', xp_earned,
                'firstCompletedAt', extract(epoch FROM first_completed_at), 'lastCompletedAt', extract(epoch FROM last_completed_at))::text AS doc
            FROM lesson_progress WHERE installation_id = \(bind: installationID.uuid)
            """)
        // Imported achievements have no event of their own, so achievements come from their table.
        let recorded = try await sql.raw("""
            SELECT key FROM (
                SELECT type || ':' || CASE type WHEN 'lessonCompleted' THEN payload ->> 'lessonAttemptId' WHEN 'reviewCompleted' THEN payload ->> 'reviewSessionId'
                    WHEN 'dailyGoalMet' THEN payload ->> 'localDate' ELSE '' END AS key
                FROM progress_events WHERE installation_id = \(bind: installationID.uuid) AND status = 'accepted'
                    AND type IN ('lessonCompleted', 'reviewCompleted', 'dailyGoalMet', 'legacyProgressImported')
                UNION ALL
                SELECT 'achievementUnlocked:' || achievement_key FROM installation_achievements WHERE installation_id = \(bind: installationID.uuid)
            ) AS recorded WHERE key IN (SELECT value FROM jsonb_array_elements_text(\(bind: try CanonicalJSON.string(onceKeys.sorted()))::jsonb))
            """).all().map { try $0.decode(column: "key", as: String.self) }
        return ProgressState(totalXP: totalXP, lessons: lessons, recorded: Set(recorded))
    }

    private struct EventRow: Encodable {
        var event_id: EntityID, type: ProgressEventType, content_version: Int, lesson_id: EntityID?, word_id: EntityID?
        var occurred_at: Double, payload: JSONValue, xp_awarded: Int, local_date: LocalDay?
    }

    private struct AchievementRow: Encodable { var key: String; var unlocked_at: Double; var event_id: EntityID }

    func save(_ state: ProgressState, accepted: [(event: ProgressEvent, xp: Int)]) async throws {
        let id = installationID.uuid
        let events = try accepted.map { event, xp in
            EventRow(event_id: event.id, type: event.payload.type, content_version: event.contentVersion, lesson_id: event.lessonID, word_id: event.wordID,
                     occurred_at: event.occurredAt.timeIntervalSince1970, payload: try event.payload.json(), xp_awarded: xp, local_date: event.activeDay)
        }
        try await sql.raw("""
            INSERT INTO progress_events (event_id, installation_id, type, payload_version, content_version, lesson_id, word_id, occurred_at, payload, status, xp_awarded, local_date)
            SELECT event_id, \(bind: id), type, 1, content_version, lesson_id, word_id, to_timestamp(occurred_at), payload, 'accepted', xp_awarded, local_date
            FROM jsonb_to_recordset(\(bind: try CanonicalJSON.string(events))::jsonb) AS e(event_id uuid, type text, content_version integer, lesson_id uuid, word_id uuid,
                occurred_at double precision, payload jsonb, xp_awarded integer, local_date date)
            """).run()

        let lessons = state.changedLessons.compactMap { state.lessons[$0] }
        if !lessons.isEmpty {
            try await sql.raw("""
                INSERT INTO lesson_progress (installation_id, lesson_id, best_stars, best_accuracy, completed_count, xp_earned, first_completed_at, last_completed_at)
                SELECT \(bind: id), "lessonID", "bestStars", "bestAccuracy", "completedCount", "xpEarned", to_timestamp("firstCompletedAt"), to_timestamp("lastCompletedAt")
                FROM jsonb_to_recordset(\(bind: try CanonicalJSON.string(lessons))::jsonb) AS l("lessonID" uuid, "bestStars" smallint, "bestAccuracy" numeric,
                    "completedCount" integer, "xpEarned" integer, "firstCompletedAt" double precision, "lastCompletedAt" double precision)
                ON CONFLICT (installation_id, lesson_id) DO UPDATE SET best_stars = excluded.best_stars, best_accuracy = excluded.best_accuracy,
                    completed_count = excluded.completed_count, xp_earned = excluded.xp_earned,
                    first_completed_at = excluded.first_completed_at, last_completed_at = excluded.last_completed_at
                """).run()
        }
        if !state.newAchievements.isEmpty {
            let rows = state.newAchievements.map { AchievementRow(key: $0, unlocked_at: $1.occurredAt.timeIntervalSince1970, event_id: $1.id) }
            try await sql.raw("""
                INSERT INTO installation_achievements (installation_id, achievement_key, unlocked_at, event_id)
                SELECT \(bind: id), key, to_timestamp(unlocked_at), event_id
                FROM jsonb_to_recordset(\(bind: try CanonicalJSON.string(rows))::jsonb) AS a(key text, unlocked_at double precision, event_id uuid)
                """).run()
        }
        try await sql.raw("UPDATE installation_progress SET total_xp = \(bind: state.totalXP), last_event_received_at = now() WHERE installation_id = \(bind: id)").run()

        // Lessons can arrive late and out of order, so the streak is worked out from all days.
        guard events.contains(where: { $0.local_date != nil }) else { return }
        let days = try await sql.raw("SELECT DISTINCT local_date::text AS day FROM progress_events WHERE installation_id = \(bind: id) AND type = 'lessonCompleted' AND status = 'accepted'")
            .all().compactMap { LocalDay(try $0.decode(column: "day", as: String.self)) }
        try await sql.raw("""
            UPDATE installation_progress SET current_streak_days = \(bind: ProgressRules.streak(days)), last_active_date = \(bind: days.max()?.description)::text::date
            WHERE installation_id = \(bind: id)
            """).run()
    }
}

struct ProgressService {
    let database: any Database
    let content: PublishedContentCache
    let installationID: EntityID

    static let maximumEvents = 500

    private enum Parsed: Sendable { case event(ProgressEvent), refused(ProgressRejection) }

    func sync(_ values: [JSONValue], now: Date = Date()) async throws -> ProgressSyncResponse {
        guard values.count <= Self.maximumEvents else { throw APIError.payloadTooLarge("Send at most \(Self.maximumEvents) events at a time") }
        var validator = Validator()
        if values.isEmpty { validator.fail("events", "required", "Must not be empty") }
        var ids: [EntityID] = [], parsed: [Parsed] = []
        for (index, value) in values.enumerated() {
            guard let object = value.objectValue, case .string(let raw)? = object["eventId"], let id = EntityID(raw) else {
                validator.fail("events[\(index)].eventId", "invalid_value", "Must be a UUID")
                continue
            }
            ids.append(id)
            do throws(ProgressRejection) { parsed.append(.event(try ProgressEvent(id: id, object, now: now))) } catch { parsed.append(.refused(error)) }
        }
        try validator.throwIfInvalid()

        let events = parsed.compactMap { if case .event(let event) = $0 { event } else { nil } }
        let contents = try await loadContent(Set(events.map(\.contentVersion)))
        let onceKeys = Set(events.compactMap(\.payload.onceKey))
        // Older events first; the sort keeps the order of events with the same time.
        let order = parsed.indices.sorted { lhs, rhs in
            func time(_ index: Int) -> Date { if case .event(let event) = parsed[index] { event.occurredAt } else { .distantPast } }
            return (time(lhs), lhs) < (time(rhs), rhs)
        }

        return try await database.transaction { [ids, parsed] database in
            let repository = ProgressRepository(sql: database.sql, installationID: installationID)
            let totalXP = try await repository.lock()
            var stored = try await repository.stored(Set(ids))
            var state = try await repository.state(totalXP: totalXP, onceKeys: onceKeys)
            var results: [Int: ProgressEventResult] = [:]
            var accepted: [(event: ProgressEvent, xp: Int)] = []
            for index in order {
                var result = ProgressEventResult(eventId: ids[index], status: .duplicate)
                do throws(ProgressRejection) {
                    if let own = stored[ids[index]] {
                        if !own { throw .eventIDConflict }
                    } else {
                        switch parsed[index] {
                        case .refused(let reason): throw reason
                        case .event(let event):
                            guard let content = contents[event.contentVersion] else { throw .unknownContentVersion }
                            let xp = try state.apply(event, content)
                            accepted.append((event, xp))
                            stored[event.id] = true
                            (result.status, result.xpAwarded) = (.accepted, xp)
                        }
                    }
                } catch {
                    (result.status, result.reason) = (.rejected, error)
                }
                results[index] = result
            }
            if !accepted.isEmpty { try await repository.save(state, accepted: accepted) }
            return ProgressSyncResponse(results: ids.indices.compactMap { results[$0] }, snapshot: try await repository.snapshot())
        }
    }

    /// The content behind each version number an event names; versions that do not exist are left out.
    private func loadContent(_ versions: Set<Int>) async throws -> [Int: ProgressContent] {
        let sql = database.sql
        var contents: [Int: ProgressContent] = [:]
        for version in versions where version <= Int(Int32.max) {
            var number = version
            if version == 0 {
                // Content bundled with the app is the seed, which is normally version 1.
                number = try await sql.integer("SELECT version AS value FROM content_versions ORDER BY (source = 'seed') DESC, version LIMIT 1")
                // A rejection is final and would lose the learner's progress; 503 makes the app try later.
                guard number > 0 else { throw APIError.unavailable("No content has been published yet") }
            }
            contents[version] = try await content.version(number, sql).flatMap { ProgressContent($0.package) }
        }
        return contents
    }
}

/// `/progress`: only for the installation of the access token.
struct ProgressController: RouteCollection {
    private struct SyncRequest: Decodable { var events: [JSONValue] }

    func boot(routes: any RoutesBuilder) throws {
        routes.get { request async throws in
            try Response.json(try await ProgressRepository(sql: request.db.sql, installationID: try request.installationID).snapshot())
        }
        routes.post("sync") { request async throws in
            let id = try request.installationID, app = request.application
            try await app.rateLimiter.hit("sync:\(id)", app.appConfig.rateLimits.syncPerInstallation)
            let response = try await ProgressService(database: request.db, content: app.publishedContent, installationID: id).sync(request.jsonBody(SyncRequest.self).events)
            for (status, results) in Dictionary(grouping: response.results, by: \.status) { AppMetrics.progressEvents(status, results.count) }
            let reasons = Dictionary(grouping: response.results.compactMap(\.reason), by: \.self).map { "\($0.rawValue)=\($1.count)" }.sorted()
            if !reasons.isEmpty { request.logger.notice("Progress events rejected", metadata: ["reasons": "\(reasons.joined(separator: " "))"]) }
            return try Response.json(response)
        }
    }
}
