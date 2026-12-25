@testable import App
import ContractKit
import Foundation
import Testing
import Vapor

extension DatabaseTests {
    @Suite("Publishing")
    struct PublishingTests {
        static func issues(_ reply: API.Reply) -> [[String: Any]] { reply.json["issues"] as? [[String: Any]] ?? [] }

        /// `severity code field` of the issues about one item.
        static func issues(_ reply: API.Reply, about id: String) -> Set<String> {
            Set(issues(reply).filter { $0["entityId"] as? String == id }.map { "\($0["severity"]!) \($0["code"]!) \($0["field"] ?? "-")" })
        }

        /// The minimum that can be published: two words, a lesson and a path, through the API.
        static func smallCourse(_ api: API) async throws -> (words: [String], lesson: String, path: String, category: String) {
            // Only the seed's reward configuration is needed.
            try await api.sql.raw("""
                INSERT INTO reward_configurations (key, xp_per_correct, perfect_lesson_bonus, review_bonus, replay_xp_scale, star_thresholds, daily_goal_options, is_default)
                VALUES ('default', 10, 5, 5, 0.25, '[{"minimumAccuracy": 0.5, "stars": 1}]', '{10,20}', true)
                """).run()
            let category = try await api.send(.POST, "admin/categories", API.category("C", 0), schema: "Category", expect: .created).id
            var words: [String] = []
            for (name, recording) in [("a", "Vegetables/brinjal"), ("b", "Vegetables/turnip")] {
                let audio = try await api.upload(try API.recording(recording), "audio/mpeg", declaring: ["originalFilename": "private name.mp3"]).id
                let input = API.word(name, status: "verified").setting("audioAssetId", audio).setting("notes", "for editors").setting("categoryIds", [category]).setting("visual", ["kind": "emoji", "value": "🍆"])
                words.append(try await api.send(.POST, "admin/words", input, schema: "Word", expect: .created).id)
            }
            let lesson = try await api.send(.POST, "admin/lessons", API.lesson("L", words: words), schema: "Lesson", expect: .created).id
            let unit: [String: Any] = ["title": "U", "categoryId": category, "lessonIds": [lesson]]
            let path = try await api.send(.POST, "admin/learning-paths", ["title": "P", "units": [unit]], schema: "LearningPath", expect: .created).id
            return (words, lesson, path, category)
        }

        @Test("Create words, upload MP3s, add to a lesson, validate, publish: the manifest lists them")
        func endToEnd() async throws {
            try await API.run { api async throws in
                let publisher = try await api.signedIn(.publisher)
                for path in ["manifest", "versions/1", "lexicon", "categories", "learning-paths", "lessons/\(PermissionTests.id)"] { try await api.send(.GET, "content/\(path)", expect: .notFound) }
                for path in ["features", "rewards", "entitlements"] { try await api.send(.GET, "config/\(path)", expect: .notFound) }

                let course = try await Self.smallCourse(publisher)
                let report = try await publisher.send(.POST, "admin/content/validate", schema: "ValidationReport")
                #expect(report.json["valid"] as? Bool == true && Self.issues(report).isEmpty, "\(report.json)")
                let revision = report.json["draftRevision"] as! Int
                #expect(try await publisher.send(.POST, "admin/content/publish", ["notes": "n", "expectedDraftRevision": revision - 1], expect: .conflict).code == "draft_changed")
                #expect(try await publisher.send(.POST, "admin/content/publish", ["notes": " "], expect: .unprocessableEntity).issues == ["notes": "required"])
                let publication = try await publisher.send(.POST, "admin/content/publish", ["notes": " First ", "expectedDraftRevision": revision], schema: "Publication", expect: .created)
                #expect(publication.json["version"] as? Int == 1 && publication.json["notes"] as? String == "First" && publication.json["isActive"] as? Bool == true)

                // Manifest, package and files are all consistent and downloadable.
                let manifest = try await api.send(.GET, "content/manifest", schema: "ContentManifest")
                #expect(SHA256Hex.of(manifest.data) == publication.json["manifestSha256"] as? String && manifest.etag == "\"\(SHA256Hex.of(manifest.data))\"")
                let package = try #require(try await api.download(manifest.json["packageUrl"] as! String))
                #expect(SHA256Hex.of(package) == manifest.json["packageSha256"] as? String && package.count == manifest.json["packageByteSize"] as? Int)
                let assets = try #require(manifest.json["assets"] as? [[String: Any]])
                #expect(assets.count == 2)
                for asset in assets {
                    #expect(asset["lessonIds"] as? [String] == [course.lesson])
                    #expect(SHA256Hex.of(try #require(try await api.download(asset["url"] as! String))) == asset["sha256"] as? String)
                }
                let version = try await api.send(.GET, "content/versions/1", schema: "ContentPackage")
                #expect(version.data == package && version.headers.first(name: .cacheControl)?.contains("immutable") == true)
                #expect(version.json["publishedAt"] as? String == publication.json["publishedAt"] as? String)

                // Editor-only data does not reach learners.
                let text = String(decoding: package, as: UTF8.self)
                #expect(!text.contains("for editors") && !text.contains("private name") && !text.contains("draft"))

                // Caching.
                for path in ["content/manifest", "content/versions/1", "content/categories", "config/rewards"] {
                    let schema = ["content/manifest": "ContentManifest", "content/versions/1": "ContentPackage", "content/categories": "[Category]"][path] ?? "RewardConfiguration"
                    let reply = try await api.send(.GET, path, schema: schema)
                    #expect(reply.headers.first(name: .eTag) == "\"\(SHA256Hex.of(reply.data))\"")
                    let unchanged = try await api.send(.GET, path, headers: ["If-None-Match": "\"x\", W/\(reply.headers.first(name: .eTag)!)"], expect: .notModified)
                    #expect(unchanged.data.isEmpty)
                }

                // Publishing is not an edit: revisions and the draft revision stay.
                let word = try await publisher.send(.GET, "admin/words/\(course.words[0])", schema: "Word").json
                #expect(word["status"] as? String == "published" && word["revision"] as? Int == 1 && word["notes"] as? String == "for editors")
                #expect(try await publisher.send(.POST, "admin/content/validate", schema: "ValidationReport").json["draftRevision"] as? Int == revision)
                let dashboard = try await publisher.send(.GET, "admin/dashboard", schema: "Dashboard").json
                #expect(dashboard["draftChangeCount"] as? Int == 0 && dashboard["activeVersion"] as? Int == 1 && (dashboard["recentPublications"] as? [Any])?.count == 1)
                #expect(try await publisher.send(.GET, "admin/audit-log?entityType=publication", schema: "AuditPage").items.first?["action"] as? String == "publication.published")
            }
        }

        @Test("Published versions never change; rolling back publishes the old content as a new version")
        func rollback() async throws {
            try await API.run { api async throws in
                let publisher = try await api.signedIn(.publisher)
                let course = try await Self.smallCourse(publisher)
                func publish() async throws { try await publisher.send(.POST, "admin/content/publish", ["notes": "n"], schema: "Publication", expect: .created) }
                try await publish()
                let first = try await api.send(.GET, "content/versions/1", schema: "ContentPackage")
                func title() async throws -> String? { try await api.send(.GET, "content/lessons/\(course.lesson)", schema: "Lesson").json["title"] as? String }
                func draft() async throws -> [String?] {
                    let lesson = try await publisher.send(.GET, "admin/lessons/\(course.lesson)", schema: "Lesson").json
                    return [lesson["title"] as? String, lesson["status"] as? String]
                }

                try await publisher.send(.PATCH, "admin/lessons/\(course.lesson)", API.lesson("L2", words: course.words), schema: "Lesson", ifMatch: "\"1\"")
                #expect(try await title() == "L") // an edit does not reach learners
                #expect(try await draft() == ["L2", "draft"])
                try await publish()
                #expect(try await title() == "L2")
                #expect(try await draft() == ["L2", "published"])

                let rolledBack = try await publisher.send(.POST, "admin/content/publications/1/rollback", ["notes": "Undo"], schema: "Publication", expect: .created).json
                #expect(rolledBack["version"] as? Int == 3 && rolledBack["rolledBackFromVersion"] as? Int == 1)
                #expect(try await title() == "L")
                #expect(try await draft() == ["L2", "draft"]) // the draft keeps the edit and shows it as unpublished
                #expect(try await publisher.send(.GET, "admin/words/\(course.words[0])", schema: "Word").json["status"] as? String == "published")

                let third = try await api.send(.GET, "content/versions/3", schema: "ContentPackage")
                func content(_ reply: API.Reply) -> NSDictionary { reply.json.filter { !["version", "publishedAt"].contains($0.key) } as NSDictionary }
                #expect(content(first) == content(third) && third.json["version"] as? Int == 3)
                #expect(try await api.send(.GET, "content/manifest", schema: "ContentManifest").json["version"] as? Int == 3)
                #expect(try await api.send(.GET, "content/versions/1", schema: "ContentPackage").data == first.data)

                let history = try await publisher.send(.GET, "admin/content/publications", schema: "[Publication]").array
                #expect(history.map { $0["version"] as? Int } == [3, 2, 1] && history.map { $0["isActive"] as? Bool } == [true, false, false])
                for missing in ["9", "0", "x", "99999999999999999999"] { try await publisher.send(.POST, "admin/content/publications/\(missing)/rollback", ["notes": "n"], expect: .notFound) }
                await DatabaseTestSupport.expectFailure(api.sql, sqlState: "23001", "UPDATE content_versions SET package = '{}' WHERE version = 1")
            }
        }

        @Test("What learners can reach must be complete; unfinished work elsewhere is left out")
        func validation() async throws {
            try await API.run { api async throws in
                let root = try await api.signedIn(.superAdmin)
                let empty = try await root.send(.POST, "admin/content/validate", schema: "ValidationReport")
                #expect(Self.issues(empty).map { $0["code"] as? String } == ["nothing_to_publish", "required"])

                let course = try await Self.smallCourse(root)
                // Unfinished and unreachable: a word and a lesson that uses it, plus a complete lesson in no path.
                let loose = try await root.send(.POST, "admin/words", ["writtenForms": [String](), "translations": [["language": "ur", "value": "x"]], "categoryIds": [String]()], schema: "Word", expect: .created).id
                let looseLesson = try await root.send(.POST, "admin/lessons", API.lesson("Loose", words: [loose]).setting("exerciseSequence", [String]()), schema: "Lesson", expect: .created).id
                let unplaced = try await root.send(.POST, "admin/lessons", API.lesson("Unplaced", words: course.words), schema: "Lesson", expect: .created).id
                var report = try await root.send(.POST, "admin/content/validate", schema: "ValidationReport")
                #expect(report.json["valid"] as? Bool == true)
                #expect(Self.issues(report, about: loose) == ["warning missing_translation translations", "warning missing_written_form writtenForms", "warning missing_audio audioAssetId"])
                #expect(Self.issues(report, about: looseLesson) == ["warning incomplete_word wordIds[0]", "warning empty_lesson exerciseSequence"])
                #expect(Self.issues(report, about: unplaced) == ["warning not_in_learning_path -"])
                try await root.send(.POST, "admin/content/publish", ["notes": "n"], schema: "Publication", expect: .created)
                let package = try await api.send(.GET, "content/versions/1", schema: "ContentPackage").json
                #expect((package["words"] as! [[String: Any]]).count == 2)
                #expect(Set((package["lessons"] as! [[String: Any]]).map { $0["id"] as! String }) == [course.lesson, unplaced])
                #expect(try await root.send(.GET, "admin/words/\(loose)", schema: "Word").json["status"] as? String == "draft")

                // The same gaps in a reachable lesson are errors.
                let steps: [[String: Any]] = [
                    ["type": "pictureRecognition", "questionCount": 1, "difficulty": "beginner"], ["type": "wordRecognition", "questionCount": 1, "difficulty": "beginner", "config": ["promptScript": "Arab"]],
                    ["type": "memoryMatching", "questionCount": 1, "difficulty": "beginner", "config": ["pairCount": 6]], ["type": "listenAndIdentify", "questionCount": 1, "difficulty": "beginner", "answerChoiceCount": 4],
                    ["type": "reviewChallenge", "questionCount": 1, "difficulty": "beginner", "config": ["sourceLessonIds": [unplaced]]],
                ]
                let audio = try await root.send(.GET, "admin/words/\(course.words[1])", schema: "Word").json["audioAssetId"]!
                try await root.send(.PATCH, "admin/words/\(course.words[1])", API.word("b", status: "unverified").setting("audioAssetId", audio), schema: "Word", ifMatch: "\"1\"")
                try await root.send(.PATCH, "admin/words/\(course.words[0])", API.word("a", status: "verified").setting("status", "archived"), schema: "Word", ifMatch: "\"1\"")
                try await root.send(.PATCH, "admin/lessons/\(course.lesson)", API.lesson("L", words: course.words + [loose]).setting("exerciseSequence", steps), schema: "Lesson", ifMatch: "\"1\"")
                report = try await root.send(.POST, "admin/content/publish", ["notes": "n"], schema: "ValidationReport", expect: .unprocessableEntity)
                #expect(report.json["valid"] as? Bool == false)
                #expect(Self.issues(report, about: course.words[1]) == ["error unverified_written_form writtenForms"])
                #expect(Self.issues(report, about: loose).contains("error missing_audio audioAssetId"))
                #expect(Self.issues(report, about: course.lesson) == [
                    "error broken_reference wordIds[0]", "error insufficient_words exerciseSequence[0]", "error insufficient_words exerciseSequence[1]",
                    "warning insufficient_words exerciseSequence[2].config.pairCount", "warning insufficient_words exerciseSequence[3].answerChoiceCount",
                    "error broken_reference exerciseSequence[4].config.sourceLessonIds[0]",
                ])
                #expect(try await api.send(.GET, "content/manifest", schema: "ContentManifest").json["version"] as? Int == 1)

                // Archived lesson and category in a path.
                try await root.send(.PATCH, "admin/lessons/\(course.lesson)", API.lesson("L", words: course.words).setting("status", "archived"), schema: "Lesson", ifMatch: "\"2\"")
                try await root.send(.PATCH, "admin/categories/\(course.category)", API.category("C", 0).setting("status", "archived"), schema: "Category", ifMatch: "\"1\"")
                report = try await root.send(.POST, "admin/content/validate", schema: "ValidationReport")
                #expect(Self.issues(report, about: course.path) == ["error broken_reference units[0].categoryId", "error broken_reference units[0].lessonIds[0]"])
            }
        }

        @Test("The seed: 61 recordings uploaded, version 1 published, repeatable, paged")
        func seed() async throws {
            try await API.run { api async throws in
                _ = try await api.importSeed()
                #expect(try await api.uploadSeedRecordings() == .init(created: 61, existing: 0))
                #expect(try await api.uploadSeedRecordings() == .init(created: 0, existing: 61))
                let files = try api.app.assetStorage.objects, lost = "assets/\(UUIDv5.seedID(.asset, "SoundResource/Vegetables/brinjal.mp3").uuidString.lowercased())/v1.mp3"
                try await files.delete(lost)
                #expect(try await api.uploadSeedRecordings() == .init(created: 1, existing: 60)) // storage was emptied, database was not

                // The same draft, version and time give the same bytes.
                let time = Date(timeIntervalSince1970: 1_800_000_000)
                func bytes() async throws -> Data { try CanonicalJSON.encoder.encode(DraftReview(try await DraftContent.load(api.sql)).package(version: 1, publishedAt: time)) }
                #expect(try await bytes() == bytes())

                try await api.publishSeed()
                let manifest = try await api.send(.GET, "content/manifest", schema: "ContentManifest").json
                let assets = manifest["assets"] as! [[String: Any]]
                #expect(assets.count == 61 && assets.allSatisfy { ($0["lessonIds"] as? [Any])?.isEmpty == false })
                let package = try await api.send(.GET, "content/versions/1", schema: "ContentPackage").json
                let seed = try JSONSerialization.jsonObject(with: Data(contentsOf: Contract.contractsDir.appending(path: "seed/content-package.json"))) as! [String: Any]
                func rows(_ package: [String: Any], _ key: String) -> NSArray {
                    (package[key] as! [[String: Any]]).map { $0.filter { $0.key != "updatedAt" } }.sorted { ($0["id"] as! String) < ($1["id"] as! String) } as NSArray
                }
                for key in ["words", "categories", "lessons", "learningPaths", "rewardConfigurations"] { #expect(rows(package, key) == rows(seed, key), "\(key)") }
                #expect(package["features"] as! NSDictionary == seed["features"] as! NSDictionary)
                #expect(try await api.send(.GET, "config/features", schema: "FeatureFlags").json as NSDictionary == seed["features"] as! NSDictionary)
                #expect(try await api.send(.GET, "config/entitlements", schema: "EntitlementConfiguration").json as NSDictionary == seed["entitlements"] as! NSDictionary)
                #expect(try await api.send(.GET, "content/learning-paths", schema: "[LearningPath]").array.count == 1)

                var ids: [String] = [], cursor: String?
                repeat {
                    let page = try await api.send(.GET, "content/lexicon?limit=25" + (cursor.map { "&cursor=\($0)" } ?? ""), schema: "WordPage")
                    ids += page.items.map { $0["id"] as! String }
                    cursor = page.json["nextCursor"] as? String
                } while cursor != nil && ids.count < 200
                #expect(ids.count == 61 && Set(ids).count == 61)
                for bad in ["limit=0", "cursor=x", "cursor=99.0", "cursor=1.-1"] { try await api.send(.GET, "content/lexicon?\(bad)", expect: .badRequest) }

                let editor = try await api.signedIn(.contentEditor)
                #expect(try await editor.send(.GET, "admin/content/publications", schema: "[Publication]").array.first?["publishedBy"] is NSNull)
                let dashboard = try await editor.send(.GET, "admin/dashboard", schema: "Dashboard").json
                #expect(dashboard["draftChangeCount"] as? Int == 0 && dashboard["assetsPendingCount"] as? Int == 0)
            }
        }

        @Test("A storage failure publishes nothing; simultaneous publications get different versions")
        func atomicity() async throws {
            try await API.run { api async throws in
                let publisher = try await api.signedIn(.publisher)
                _ = try await Self.smallCourse(publisher)
                let working = try api.app.assetStorage
                api.app.useAssetStorage(AssetStorage(objects: FailingStorageMock(), publicBaseURL: working.publicBaseURL))
                #expect(try await publisher.send(.POST, "admin/content/publish", ["notes": "n"], expect: .serviceUnavailable).code == "unavailable")
                #expect(try await api.count("SELECT count(*) FROM content_versions") == 0)
                #expect(try await api.count("SELECT count(*) FROM words WHERE status = 'published'") == 0)
                api.app.useAssetStorage(working)

                let app = api.app, token = publisher.token!, body = ByteBuffer(string: #"{"notes":"n"}"#)
                try await withThrowingTaskGroup(of: UInt.self) { group in
                    for _ in 0..<4 {
                        group.addTask { try await app.testing().sendRequest(.POST, "v1/admin/content/publish", headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"], body: body).status.code }
                    }
                    for try await status in group { #expect(status == 201) }
                }
                #expect(try await api.count("SELECT max(version) AS count FROM content_versions") == 4)
                #expect(try await api.count("SELECT count(*) FROM content_publications WHERE is_active") == 1)
            }
        }
    }
}

/// Storage that is down.
private struct FailingStorageMock: ObjectStorage {
    struct Down: Error {}
    private func fail() -> StorageUnavailable { StorageUnavailable(underlying: Down()) }
    func presignUpload(_ key: String, headers: [String: String], expiresIn seconds: Int) async throws -> String { throw fail() }
    func byteSize(of key: String) async throws -> Int? { throw fail() }
    func read(_ key: String) async throws -> Data? { throw fail() }
    func write(_ data: Data, to key: String, contentType: String) async throws { throw fail() }
    func delete(_ key: String) async throws { throw fail() }
    func checkAvailable() async throws { throw fail() }
    func shutdown() async throws {}
}
