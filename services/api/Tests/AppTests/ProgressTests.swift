@testable import App
import ContractKit
import Foundation
import Testing
import Vapor

@Suite("Progress rules")
struct ProgressRuleTests {
    static func reward(scale: Double = 0.25, perXP: Int = 10) throws -> RewardConfiguration {
        try JSONDecoder().decode(RewardConfiguration.self, from: Data("""
            {"id": "17b08c8c-6887-5962-804d-864bfa638a22", "xpPerCorrect": \(perXP), "perfectLessonBonus": 15, "reviewBonus": 5, "replayXpScale": \(scale), "dailyGoalOptions": [],
             "starThresholds": [{"minimumAccuracy": 0.6, "stars": 2}, {"minimumAccuracy": 0.2, "stars": 1}, {"minimumAccuracy": 0.85, "stars": 3}]}
            """.utf8))
    }

    @Test("XP and stars")
    func rewards() throws {
        let reward = try Self.reward()
        #expect(ProgressRules.lessonXP(correct: 5, of: 6, replay: false, reward) == 50)
        #expect(ProgressRules.lessonXP(correct: 6, of: 6, replay: false, reward) == 75)
        #expect(ProgressRules.lessonXP(correct: 5, of: 6, replay: true, reward) == 13) // 12.5, halves round up
        #expect(ProgressRules.lessonXP(correct: 6, of: 6, replay: true, reward) == 19) // 15 + 3.75, each part rounded on its own
        #expect(ProgressRules.lessonXP(correct: 0, of: 0, replay: false, reward) == 0) // only introduces words: nothing was perfect
        #expect(ProgressRules.accuracy(correct: 0, of: 0) == 1)
        #expect([0.1, 0.2, 0.6, 0.84, 0.85, 1].map { ProgressRules.stars(accuracy: $0, reward) } == [0, 1, 2, 2, 3, 3])
    }

    @Test("Streaks: one rest day keeps the run, two end it; order and repeats do not matter")
    func streaks() {
        func streak(_ days: Int...) -> Int { ProgressRules.streak(days.map { LocalDay(number: $0) }) }
        #expect(streak() == 0)
        #expect(streak(5) == 1)
        #expect(streak(7, 5, 6, 6) == 3)
        #expect(streak(1, 3, 5) == 3)
        #expect(streak(1, 2, 5) == 1)
        #expect(streak(1, 4, 5, 7) == 3)
    }

    @Test("Calendar days")
    func days() {
        #expect(LocalDay("1970-01-02")?.number == 1)
        #expect(LocalDay("2028-02-29")?.description == "2028-02-29")
        for bad in ["2026-02-29", "2026-13-01", "2026-1-1", "26-01-01", "0000-01-01", "2026-01-01T00:00:00Z", ""] { #expect(LocalDay(bad) == nil, "\(bad)") }
        #expect(LocalDay(utcDayOf: Date(timeIntervalSince1970: -1)).number == -1)
    }
}

@Suite("Progress events")
struct ProgressEventTests {
    static let id = "deeb0660-d051-5b41-a23a-ec898ab21fb3"

    /// The payload of each type in the contract's example, by type.
    static func payloads() throws -> [ProgressEventType: [String: Any]] {
        let request = try Contract.Example(fileName: "ProgressSyncRequest--all-event-types.json").object() as! [String: Any]
        return Dictionary(uniqueKeysWithValues: (request["events"] as! [[String: Any]]).map { (ProgressEventType(rawValue: $0["type"] as! String)!, $0["payload"] as! [String: Any]) })
    }

    @Test("The code and the published JSON schemas accept the same payloads")
    func agreesWithSchemas() throws {
        let junk: [Any] = [NSNull(), true, -1, 0, 1, 1.5, 3, 4, 200, 201, 1_000_001, 86_400_001, "", "x", "words", "2026-02-30", "2026-12-16", Self.id, String(repeating: "a", count: 65), [Any](), [Self.id], [Self.id, Self.id], ["bad key!"], [String: Any]()]
        var compared = 0, accepted = 0
        for (type, payload) in try Self.payloads() {
            let schema = try Contract.fileSchema("progress-\(type.rawValue).v1.schema.json")
            func compare(_ candidate: [String: Any], _ change: String) throws {
                // One rule JSON Schema cannot express.
                if let total = candidate["questionCount"] as? Int, let correct = candidate["correctCount"] as? Int, correct > total { return }
                let text = try Contract.jsonString(candidate)
                let ours = (try? ProgressPayload(type, JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)).objectValue!)) != nil
                let theirs = try Contract.validate(text, against: schema).isValid
                #expect(ours == theirs, "\(type.rawValue) \(change): schema \(theirs), code \(ours)")
                (compared, accepted) = (compared + 1, accepted + (ours ? 1 : 0))
            }
            try compare(payload, "example")
            try compare(payload.setting("nickname", "x"), "extra field")
            for key in payload.keys {
                var without = payload
                without[key] = nil
                try compare(without, "without \(key)")
                for value in junk { try compare(payload.setting(key, value), "\(key) = \(value)") }
            }
            if let lesson = (payload["lessons"] as? [[String: Any]])?.first {
                try compare(payload.setting("lessons", [lesson.setting("nickname", "x")]), "lessons[].nickname")
                for key in lesson.keys {
                    var without = lesson
                    without[key] = nil
                    try compare(payload.setting("lessons", [without]), "lessons[] without \(key)")
                    for value in junk { try compare(payload.setting("lessons", [lesson.setting(key, value)]), "lessons[].\(key) = \(value)") }
                }
            }
        }
        #expect(compared > 500 && accepted > 50, "\(compared) compared, \(accepted) accepted")
    }

    @Test("Envelope: each problem has its own reason")
    func envelope() throws {
        let now = try Date("2026-12-16T12:00:00Z", strategy: .iso8601)
        let payloads = try Self.payloads()
        func reason(_ change: (inout [String: Any]) -> Void, _ type: ProgressEventType = .lessonCompleted) throws -> ProgressRejection? {
            var event: [String: Any] = ["type": type.rawValue, "occurredAt": "2026-12-16T09:00:00Z", "payloadVersion": 1, "contentVersion": 0, "lessonId": Self.id, "wordId": NSNull(), "payload": payloads[type]!]
            change(&event)
            let object = try JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: event)).objectValue!
            do throws(ProgressRejection) { _ = try ProgressEvent(id: .random(), object, now: now); return nil } catch { return error }
        }
        #expect(try reason { _ in } == nil)
        #expect(try reason { $0["occurredAt"] = "2026-12-16T09:00:00.123+05:30" } == nil)
        for (key, value) in [("type", 1), ("occurredAt", "yesterday"), ("occurredAt", "0001-01-01T00:00:00Z"), ("payloadVersion", 0), ("contentVersion", -1), ("lessonId", "x"), ("lessonId", NSNull()), ("wordId", 4), ("payload", "x")] as [(String, Any)] {
            #expect(try reason { $0[key] = value } == .invalidEvent, "\(key) = \(value)")
        }
        #expect(try reason { $0["type"] = "danced" } == .unknownEventType)
        #expect(try reason { $0["payloadVersion"] = 2 } == .unsupportedPayloadVersion)
        #expect(try reason { $0["occurredAt"] = "2026-12-17T11:59:59Z"; $0["payload"] = payloads[.lessonCompleted]!.setting("localDate", "2026-12-17") } == nil)
        #expect(try reason { $0["occurredAt"] = "2026-12-17T12:00:01Z"; $0["payload"] = payloads[.lessonCompleted]!.setting("localDate", "2026-12-17") } == .occurredInFuture)
        #expect(try reason { $0["payload"] = payloads[.lessonCompleted]!.setting("localDate", "2026-12-18") } == .invalidPayload)
        #expect(try reason { $0["payload"] = payloads[.lessonCompleted]!.setting("correctCount", 7) } == .invalidPayload)
        let nul = payloads[.exerciseAnswered]!.setting("exerciseType", "a\0")
        #expect(try reason({ $0["payload"] = nul }, .exerciseAnswered) == .invalidPayload) // PostgreSQL cannot store it
    }
}

extension API {
    static let lessons = ["deeb0660-d051-5b41-a23a-ec898ab21fb3", "05636047-b63f-57a3-b404-d21a40ec1108"]

    static func registration(_ id: UUID = UUID()) -> [String: Any] { ["installationId": id.uuidString, "platform": "ios", "appVersion": "2.0.0"] }

    /// A client signed in as a new installation.
    func installation() async throws -> API {
        with(token: try await send(.POST, "installations", Self.registration(), schema: "TokenPair", expect: .created).json["accessToken"] as? String)
    }

    static func event(_ type: String, _ payload: [String: Any], at time: Date = Date(), lesson: String? = nil, version: Int = 0) -> [String: Any] {
        ["eventId": UUID().uuidString, "type": type, "occurredAt": time.formatted(.iso8601), "payloadVersion": 1, "contentVersion": version, "lessonId": lesson ?? NSNull(), "payload": payload]
    }

    static func finished(_ lesson: String = lessons[0], _ correct: Int = 6, of total: Int = 6, at time: Date = Date(), attempt: UUID = UUID(), version: Int = 0, day: String? = nil) -> [String: Any] {
        var payload: [String: Any] = ["lessonAttemptId": attempt.uuidString, "mode": "words", "questionCount": total, "correctCount": correct]
        payload["localDate"] = day
        return event("lessonCompleted", payload, at: time, lesson: lesson, version: version)
    }

    static func reviewed(_ session: UUID = UUID()) -> [String: Any] {
        event("reviewCompleted", ["reviewSessionId": session.uuidString, "mode": "words", "questionCount": 2, "correctCount": 2, "wordIds": [String]()])
    }

    /// Results as `status`, `status:reason` or `accepted:xp`, and the snapshot.
    func sync(_ events: [[String: Any]]) async throws -> (results: [String], snapshot: [String: Any]) {
        let reply = try await send(.POST, "progress/sync", ["events": events], schema: "ProgressSyncResponse").json
        let results = reply["results"] as! [[String: Any]]
        #expect(results.map { ($0["eventId"] as! String).uppercased() } == events.map { ($0["eventId"] as! String).uppercased() })
        return (results.map { result in
            let detail = result["reason"] as? String ?? (result["xpAwarded"] as? Int).map(String.init)
            return ([result["status"] as? String, detail].compactMap(\.self)).joined(separator: ":")
        }, reply["snapshot"] as! [String: Any])
    }
}

extension DatabaseTests {
    @Suite("Installations")
    struct InstallationTests {
        @Test("Register once; the session reaches progress and nothing else")
        func register() async throws {
            try await API.run { api async throws in
                let id = UUID()
                let pair = try await api.send(.POST, "installations", API.registration(id), schema: "TokenPair", headers: ["User-Agent": "Phone of a child"], expect: .created).json
                let device = api.with(token: pair["accessToken"] as? String)
                #expect(try await device.send(.GET, "progress", schema: "ProgressSnapshot").json as NSDictionary
                    == Contract.Example(fileName: "ProgressSnapshot--empty.json").object() as! NSDictionary)
                #expect(try await api.count("SELECT count(*) FROM refresh_tokens WHERE user_agent IS NOT NULL") == 0)
                #expect(try await api.count("SELECT (expires_at::date - now()::date)::int AS count FROM refresh_tokens") == 400)

                #expect(try await api.send(.POST, "installations", API.registration(id), expect: .conflict).code == "conflict")
                #expect(try await api.send(.POST, "installations", ["installationId": "x", "platform": "ios", "appVersion": "1"], expect: .unprocessableEntity).issues == ["installationId": "invalid_value"])
                #expect(try await api.send(.POST, "installations", API.registration().setting("platform", "android"), expect: .unprocessableEntity).issues == ["platform": "invalid_value"])
                #expect(try await api.send(.POST, "installations", API.registration().setting("appVersion", " "), expect: .unprocessableEntity).issues == ["appVersion": "required"])

                for path in ["auth/me", "admin/words", "admin/dashboard"] { try await device.send(.GET, path, expect: .unauthorized) }
                let admin = try await api.signedIn(.superAdmin)
                try await admin.send(.GET, "progress", expect: .unauthorized)
                try await admin.send(.POST, "progress/sync", ["events": [API.reviewed()]], expect: .unauthorized)
                try await api.send(.GET, "progress", expect: .unauthorized)

                try await api.sql.raw("UPDATE installations SET revoked_at = now()").run()
                try await device.send(.GET, "progress", expect: .unauthorized)
                #expect(try await api.send(.POST, "auth/refresh", ["refreshToken": pair["refreshToken"]!], expect: .unauthorized).code == "refresh_token_invalid")
            }
        }

        @Test("A lost refresh answer does not lock the device out, but a stolen token still ends the session")
        func refresh() async throws {
            try await API.run { api async throws in
                func refresh(_ pair: [String: Any], expect status: HTTPStatus = .ok) async throws -> [String: Any] {
                    try await api.send(.POST, "auth/refresh", ["refreshToken": pair["refreshToken"]!], schema: status == .ok ? "TokenPair" : nil, expect: status).json
                }
                func works(_ pair: [String: Any], expect status: HTTPStatus = .ok) async throws {
                    try await api.with(token: pair["accessToken"] as? String).send(.GET, "progress", schema: status == .ok ? "ProgressSnapshot" : nil, expect: status)
                }
                let first = try await api.send(.POST, "installations", API.registration(), schema: "TokenPair", expect: .created).json
                _ = try await refresh(first) // the answer is lost
                _ = try await refresh(first) // lost again
                let third = try await refresh(first)
                try await works(third)
                #expect(try await api.count("SELECT count(*) FROM refresh_tokens WHERE revoked_at IS NULL") == 1)
                let fourth = try await refresh(third)
                try await works(fourth)
                // `third` was used, so `first` is now a copy in someone else's hands.
                #expect(try await refresh(first, expect: .unauthorized)["code"] as? String == "refresh_token_reused")
                try await works(fourth, expect: .unauthorized)
                #expect(try await refresh(fourth, expect: .unauthorized)["code"] as? String == "refresh_token_invalid")
            }
        }

        @Test("Registration is limited per address")
        func limits() async throws {
            try await API.run({ $0.rateLimits.registrationPerIP.limit = 2; $0.rateLimits.syncPerInstallation.limit = 1 }) { api async throws in
                let device = try await api.installation(), other = try await api.installation()
                #expect(try await api.send(.POST, "installations", API.registration(), expect: .tooManyRequests).code == "rate_limited")
                try await device.send(.POST, "progress/sync", ["events": [String]()], expect: .unprocessableEntity)
                try await device.send(.POST, "progress/sync", ["events": [String]()], expect: .tooManyRequests)
                try await other.send(.POST, "progress/sync", ["events": [String]()], expect: .unprocessableEntity)
            }
        }
    }

    @Suite("Progress sync")
    struct ProgressSyncTests {
        @Test("Retries, duplicates and re-sent play-throughs never award XP twice")
        func idempotency() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let device = try await api.installation(), other = try await api.installation()
                let attempt = UUID(), session = UUID()
                let events = [API.finished(attempt: attempt), API.reviewed(session)]
                let first = try await device.sync(events)
                #expect(first.results == ["accepted:75", "accepted:5"] && first.snapshot["totalXp"] as? Int == 80)

                let retry = try await device.sync(events)
                #expect(retry.results == ["duplicate", "duplicate"] && retry.snapshot as NSDictionary == first.snapshot as NSDictionary)
                let renamed = try await device.sync([API.finished(attempt: attempt), API.reviewed(session), API.finished(API.lessons[1], attempt: attempt)])
                #expect(renamed.results == Array(repeating: "rejected:already_recorded", count: 3) && renamed.snapshot["totalXp"] as? Int == 80)
                #expect(try await other.sync(events).results == Array(repeating: "rejected:event_id_conflict", count: 2))
                #expect(try await other.send(.GET, "progress", schema: "ProgressSnapshot").json["totalXp"] as? Int == 0)

                let twice = API.finished(API.lessons[1])
                #expect(try await device.sync([twice, twice]).results == ["accepted:75", "duplicate"])
                #expect(try await device.send(.GET, "progress", schema: "ProgressSnapshot").json["totalXp"] as? Int == 155)
                #expect(try await api.count("SELECT sum(xp_awarded)::int AS count FROM progress_events") == 155)
                // Another learner's same attempt ID is independent.
                #expect(try await other.sync([API.finished(attempt: attempt)]).results == ["accepted:75"])
            }
        }

        @Test("The same batch sent eight times at once counts once")
        func concurrency() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let device = try await api.installation(), app = api.app, token = device.token!
                let body = ByteBuffer(data: try JSONSerialization.data(withJSONObject: ["events": [API.finished(), API.reviewed(), API.finished(API.lessons[1], 3)]]))
                let replies = try await withThrowingTaskGroup(of: String.self) { group in
                    for _ in 0..<8 {
                        group.addTask {
                            let reply = try await app.testing().sendRequest(.POST, "v1/progress/sync", headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"], body: body)
                            return "\(reply.status.code) \(String(buffer: reply.body).components(separatedBy: "accepted").count - 1)"
                        }
                    }
                    return try await group.reduce(into: []) { $0.append($1) }
                }
                #expect(replies.sorted() == Array(repeating: "200 0", count: 7) + ["200 3"])
                let progress = try await device.send(.GET, "progress", schema: "ProgressSnapshot").json
                #expect(progress["totalXp"] as? Int == 110 && (progress["lessons"] as? [[String: Any]])?.map { $0["completedCount"] as? Int } == [1, 1])
            }
        }

        @Test("The contract's example: every event type, applied in time order")
        func example() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let device = try await api.installation()
                let request = try Contract.Example(fileName: "ProgressSyncRequest--all-event-types.json").object() as! [String: Any]
                let events = request["events"] as! [[String: Any]]
                let reply = try await device.sync(events)
                // The import comes last in the list but happened first, so the lesson is a replay.
                #expect(reply.results == ["accepted:0", "accepted:0", "accepted:5", "accepted:0", "accepted:0", "accepted:95"])
                var expected = try Contract.Example(fileName: "ProgressSnapshot--after-sync.json").object() as! [String: Any]
                var snapshot = reply.snapshot
                #expect(snapshot["lastEventReceivedAt"] is String)
                (expected["lastEventReceivedAt"], snapshot["lastEventReceivedAt"]) = (nil, nil)
                expected["currentStreakDays"] = snapshot["currentStreakDays"] // depends on today's date
                func sorted(_ value: [String: Any]) -> NSDictionary {
                    value.setting("lessons", (value["lessons"] as! [[String: Any]]).sorted { ($0["lessonId"] as! String) < ($1["lessonId"] as! String) }) as NSDictionary
                }
                #expect(sorted(snapshot) == sorted(expected))

                let again = API.event("legacyProgressImported", events[5]["payload"] as! [String: Any])
                #expect(try await device.sync([again]).results == ["rejected:already_imported"])
                #expect(try await device.sync([API.event("achievementUnlocked", ["achievementKey": "firstLesson"]), API.event("dailyGoalMet", ["localDate": "2026-12-16", "goalXp": 40])]).results
                    == Array(repeating: "rejected:already_recorded", count: 2))
                #expect(try await api.count("SELECT count(*) FROM progress_events WHERE payload->>'reviewSessionId' = 'd3b07384-d9a0-4c9f-8f3e-000000000005'") == 1)
            }
        }

        @Test("Import: unfinished lessons do not count as replays; imported badges count once")
        func legacyImport() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let device = try await api.installation()
                let lessons: [[String: Any]] = [["lessonId": API.lessons[0], "stars": 0, "bestAccuracy": 0, "attempts": 0, "completedAt": NSNull()]]
                let payload: [String: Any] = ["source": "v2LearnerProfile", "totalXp": 40, "lessons": lessons, "achievementKeys": ["first-word"]]
                let unknown = payload.setting("lessons", [lessons[0].setting("lessonId", PermissionTests.id)])
                #expect(try await device.sync([API.event("legacyProgressImported", unknown)]).results == ["rejected:unknown_lesson"])
                let reply = try await device.sync([API.event("legacyProgressImported", payload), API.event("achievementUnlocked", ["achievementKey": "first-word"]), API.finished()])
                #expect(reply.results == ["accepted:40", "rejected:already_recorded", "accepted:75"])
                #expect(reply.snapshot["totalXp"] as? Int == 115 && reply.snapshot["achievementKeys"] as? [String] == ["first-word"])
            }
        }

        @Test("Rewards of the version that was played; best results are kept")
        func versions() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                try await api.sql.raw("UPDATE reward_configurations SET xp_per_correct = 20, replay_xp_scale = 0.5").run()
                let publisher = try await api.signedIn(.publisher)
                try await publisher.send(.POST, "admin/content/publish", ["notes": "n"], schema: "Publication", expect: .created)
                let device = try await api.installation(), now = Date()
                let reply = try await device.sync([
                    API.finished(at: now, version: 2), // applied last: a replay with version 2's rules
                    API.finished(API.lessons[0], 3, at: now.addingTimeInterval(-60), version: 1),
                    API.finished(API.lessons[1], 3, at: now.addingTimeInterval(-30), version: 2),
                    API.finished(API.lessons[1], 0, at: now.addingTimeInterval(-10), version: 0),
                    API.finished(version: 9), API.finished(PermissionTests.id),
                ])
                #expect(reply.results == ["accepted:68", "accepted:30", "accepted:60", "accepted:0", "rejected:unknown_content_version", "rejected:unknown_lesson"]) // 60 + 7.5 → 68
                let lessons = Dictionary(uniqueKeysWithValues: (reply.snapshot["lessons"] as! [[String: Any]]).map { ($0["lessonId"] as! String, $0) })
                #expect(lessons[API.lessons[0]]?["bestStars"] as? Int == 3 && lessons[API.lessons[0]]?["completedCount"] as? Int == 2)
                #expect(lessons[API.lessons[1]]?["bestAccuracy"] as? Double == 0.5 && lessons[API.lessons[1]]?["bestStars"] as? Int == 1)
                #expect(reply.snapshot["totalXp"] as? Int == 158)
            }
        }

        @Test("Streaks follow the learner's own calendar and end without a word")
        func streaks() async throws {
            try await API.run { api async throws in
                try await api.publishSeed()
                let device = try await api.installation(), today = LocalDay(utcDayOf: Date()).number
                func day(_ offset: Int) -> [String: Any] {
                    let day = LocalDay(number: today + offset)
                    return API.finished(at: Date(timeIntervalSince1970: Double(day.number) * 86_400), day: day.description)
                }
                func state(_ snapshot: [String: Any]) -> [String] { ["\(snapshot["currentStreakDays"]!)", snapshot["lastActiveDate"] as! String] }
                #expect(state(try await device.sync([day(-6)]).snapshot) == ["0", LocalDay(number: today - 6).description]) // over
                #expect(state(try await device.sync([day(0), day(-1)]).snapshot) == ["2", LocalDay(number: today).description])
                #expect(state(try await device.sync([day(-3)]).snapshot)[0] == "3") // arrives late, one rest day
                #expect(state(try await device.sync([day(-5)]).snapshot)[0] == "5") // joins the first day too
                // Without localDate the UTC day counts; a daily goal alone does not.
                let other = try await api.installation()
                #expect(try await other.sync([API.event("dailyGoalMet", ["localDate": LocalDay(number: today).description, "goalXp": 10])]).snapshot["lastActiveDate"] is NSNull)
                #expect(state(try await other.sync([API.finished()]).snapshot)[0] == "1")
            }
        }

        @Test("One bad event does not block the others; unusable requests are refused whole")
        func requests() async throws {
            try await API.run { api async throws in
                let device = try await api.installation()
                // Nothing published: the app must keep its events, so no final answer is given.
                #expect(try await device.send(.POST, "progress/sync", ["events": [API.finished()]], expect: .serviceUnavailable).code == "unavailable")
                try await api.publishSeed()

                let good = API.finished()
                #expect(try await device.sync([good.setting("eventId", UUID().uuidString).setting("type", "danced"), good, ["eventId": UUID().uuidString]]).results
                    == ["rejected:unknown_event_type", "accepted:75", "rejected:invalid_event"])
                #expect(try await api.count("SELECT count(*) FROM progress_events") == 1) // rejected events are not stored

                #expect(try await device.send(.POST, "progress/sync", ["events": [String]()], expect: .unprocessableEntity).issues == ["events": "required"])
                #expect(try await device.send(.POST, "progress/sync", ["events": [good, ["type": "x"], 5]], expect: .unprocessableEntity).issues
                    == ["events[1].eventId": "invalid_value", "events[2].eventId": "invalid_value"])
                try await device.send(.POST, "progress/sync", Data("{".utf8), expect: .badRequest)
                let most = (0..<500).map { _ in API.finished(API.lessons[1], 1) }
                #expect(try await device.send(.POST, "progress/sync", ["events": most + [good]], expect: .payloadTooLarge).code == "payload_too_large")
                let start = ContinuousClock.now
                #expect(try await device.sync(most).snapshot["totalXp"] as? Int == 85)
                #expect(ContinuousClock.now - start < .seconds(5))

                // Deleting an installation deletes everything about it.
                try await api.sql.raw("DELETE FROM installations").run()
                #expect(try await api.count("SELECT (SELECT count(*) FROM progress_events) + (SELECT count(*) FROM lesson_progress) + (SELECT count(*) FROM refresh_tokens) AS count") == 0)
            }
        }
    }
}
