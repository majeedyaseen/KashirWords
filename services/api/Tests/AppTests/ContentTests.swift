@testable import App
import ContractKit
import Foundation
import SQLKit
import Testing
import Vapor

extension DatabaseTests {
    @Suite("Words")
    struct WordTests {
        @Test("Create, read and replace, with ETag, trimming and an audit trail")
        func lifecycle() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let category = try await editor.send(.POST, "admin/categories", API.category("One", 0), schema: "Category", expect: .created).id
                let audio = try await api.readyAsset("audio"), image = try await api.readyAsset("image")
                let input = API.word("  form-a ").setting("categoryIds", [category]).setting("audioAssetId", audio)
                    .setting("imageAssetIds", [image]).setting("primaryImageAssetId", image).setting("visual", ["kind": "numeral", "value": "1"]).setting("notes", " ")
                let created = try await editor.send(.POST, "admin/words", input, schema: "Word", expect: .created)
                #expect(created.json["status"] as? String == "draft")
                #expect(created.json["notes"] is NSNull)
                #expect((created.json["writtenForms"] as? [[String: String]])?.first?["value"] == "form-a")
                #expect(created.id == created.id.lowercased())
                let read = try await editor.send(.GET, "admin/words/\(created.id)", schema: "Word")
                #expect(read.data == created.data)

                // PATCH replaces: omitted optional fields are cleared.
                let updated = try await editor.send(.PATCH, "admin/words/\(created.id)", API.word("form-b"), schema: "Word", ifMatch: created.etag)
                #expect(updated.json["revision"] as? Int == 2)
                #expect(updated.json["audioAssetId"] is NSNull && updated.json["visual"] is NSNull)
                #expect((updated.json["imageAssetIds"] as? [String]) == [] && (updated.json["categoryIds"] as? [String]) == [])

                let publisher = try await api.signedIn(.publisher)
                let audit = try await publisher.send(.GET, "admin/audit-log?entityType=word&entityId=\(created.id)", schema: "AuditPage", headers: ["X-Request-ID": "trace-1"])
                #expect(audit.items.map { $0["action"] as? String } == ["word.updated", "word.created"])
                let before = try #require(audit.items[0]["before"] as? [String: Any])
                #expect(Set(before.keys) == ["writtenForms", "audioAssetId", "visual", "imageAssetIds", "primaryImageAssetId", "categoryIds"]) // only what changed
                #expect((audit.items[0]["actor"] as? [String: Any])?["email"] as? String == "contenteditor@example.test")
            }
        }

        @Test("All problems are reported together, in bracket notation; nothing is stored")
        func validation() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let image = try await api.readyAsset("image"), pending = try await api.readyAsset("audio", status: "failed")
                let form = ["script": "Latn", "value": "x", "verificationStatus": "unverified"]
                let missing = PermissionTests.id
                let input: [String: Any] = [
                    "writtenForms": [form, form, ["script": "Arab", "value": " ", "verificationStatus": "unverified"]],
                    "translations": [["language": "english!", "value": String(repeating: "é", count: 201)]],
                    "categoryIds": [missing], "audioAssetId": image, "imageAssetIds": [pending, missing], "primaryImageAssetId": image, "notes": "bad\u{0}",
                ]
                #expect(try await editor.send(.POST, "admin/words", input, expect: .unprocessableEntity).issues == [
                    "writtenForms[1]": "invalid_value", "writtenForms[2].value": "required", "translations[0].value": "too_long", "translations[0].language": "invalid_value",
                    "categoryIds[0]": "broken_reference", "audioAssetId": "invalid_value", "imageAssetIds[0]": "invalid_value", "imageAssetIds[1]": "broken_reference",
                    "primaryImageAssetId": "invalid_value", "notes": "invalid_value",
                ])
                #expect(try await editor.send(.POST, "admin/words", API.word("x", script: "Cyrl"), expect: .unprocessableEntity).issues == ["writtenForms[0].script": "invalid_value"])
                #expect(try await editor.send(.POST, "admin/words", API.word("x").setting("status", "published"), expect: .unprocessableEntity).issues == ["status": "invalid_value"])
                #expect(try await api.count("SELECT count(*) FROM words") == 0)
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE entity_type = 'word'") == 0)
            }
        }

        @Test("If-Match: missing 428, stale 412, unknown word 404")
        func concurrency() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let word = try await editor.send(.POST, "admin/words", API.word("a"), schema: "Word", expect: .created)
                let path = "admin/words/\(word.id)"
                #expect(try await editor.send(.PATCH, path, API.word("b"), expect: .preconditionRequired).code == "precondition_required")
                try await editor.send(.PATCH, path, API.word("b"), schema: "Word", ifMatch: "\"1\"")
                for stale in ["\"1\"", "*", "2", "W/\"2\""] {
                    #expect(try await editor.send(.PATCH, path, API.word("c"), ifMatch: stale, expect: .preconditionFailed).code == "precondition_failed")
                }
                try await editor.send(.GET, "admin/words/\(PermissionTests.id)", expect: .notFound)
                try await editor.send(.GET, "admin/words/not-a-uuid", expect: .notFound)
                try await editor.send(.PATCH, "admin/words/\(PermissionTests.id)", API.word("c"), ifMatch: "\"1\"", expect: .notFound)
            }
        }

        @Test("Simultaneous edits of one revision: exactly one wins")
        func simultaneousEdits() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let word = try await editor.send(.POST, "admin/words", API.word("a"), schema: "Word", expect: .created)
                let app = api.app, token = editor.token!, id = word.id
                let statuses = try await withThrowingTaskGroup(of: UInt.self) { group in
                    for i in 0..<6 {
                        let body = ByteBuffer(data: try JSONSerialization.data(withJSONObject: API.word("edit-\(i)")))
                        group.addTask {
                            try await app.testing().sendRequest(.PATCH, "v1/admin/words/\(id)", headers: ["Authorization": "Bearer \(token)", "If-Match": "\"1\"", "Content-Type": "application/json"], body: body).status.code
                        }
                    }
                    return try await group.reduce(into: []) { $0.append($1) }
                }
                #expect(statuses.sorted() == [200, 412, 412, 412, 412, 412])
            }
        }

        @Test("Duplicates: same script, ignoring case and surrounding space; also under a race")
        func duplicates() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let word = try await editor.send(.POST, "admin/words", API.word("Form A"), schema: "Word", expect: .created)
                let conflict = try await editor.send(.POST, "admin/words", API.word(" form a "), expect: .conflict)
                #expect(conflict.code == "duplicate_word" && conflict.issues == ["writtenForms[0].value": "duplicate_word"])
                #expect((conflict.json["details"] as? [[String: Any]])?.first?["entityId"] as? String == word.id)
                try await editor.send(.POST, "admin/words", API.word("form a", script: "Deva"), schema: "Word", expect: .created) // other script
                try await editor.send(.PATCH, "admin/words/\(word.id)", API.word("form a"), schema: "Word", ifMatch: "\"1\"") // itself

                let check = "admin/words/duplicates?script=Latn&value=FORM%20A"
                let found = try await editor.send(.GET, check, schema: "DuplicateCheckResult")
                #expect((found.json["duplicates"] as? [[String: Any]])?.map { $0["wordId"] as? String } == [word.id])
                let own = try await editor.send(.GET, check + "&excludeId=\(word.id)", schema: "DuplicateCheckResult")
                #expect((own.json["duplicates"] as? [Any])?.isEmpty == true)
                try await editor.send(.GET, "admin/words/duplicates?value=x", expect: .badRequest)

                let app = api.app, token = editor.token!
                let body = ByteBuffer(data: try JSONSerialization.data(withJSONObject: API.word("raced")))
                let statuses = try await withThrowingTaskGroup(of: UInt.self) { group in
                    for _ in 0..<5 {
                        group.addTask {
                            try await app.testing().sendRequest(.POST, "v1/admin/words", headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"], body: body).status.code
                        }
                    }
                    return try await group.reduce(into: []) { $0.append($1) }
                }
                #expect(statuses.sorted() == [201, 409, 409, 409, 409])
            }
        }

        @Test("Only publishers verify; editors may keep, but not change, a verified form")
        func verification() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor), publisher = try await api.signedIn(.publisher)
                #expect(try await editor.send(.POST, "admin/words", API.word("a", status: "verified"), expect: .forbidden).code == "forbidden")
                let word = try await editor.send(.POST, "admin/words", API.word("a"), schema: "Word", expect: .created)
                let path = "admin/words/\(word.id)"
                try await publisher.send(.PATCH, path, API.word("a", status: "verified"), schema: "Word", ifMatch: "\"1\"")
                let verifiedAt = "SELECT count(*) FROM word_written_forms f JOIN users u ON u.id = f.verified_by WHERE u.email = 'publisher@example.test' AND f.verified_at IS NOT NULL"
                #expect(try await api.count(verifiedAt) == 1)

                try await editor.send(.PATCH, path, API.word("a", translation: "other", status: "verified"), schema: "Word", ifMatch: "\"2\"")
                #expect(try await api.count(verifiedAt) == 1) // still credited to the publisher
                try await editor.send(.PATCH, path, API.word("changed", status: "verified"), ifMatch: "\"3\"", expect: .forbidden)
                try await editor.send(.PATCH, path, API.word("changed"), schema: "Word", ifMatch: "\"3\"")
                #expect(try await api.count("SELECT count(*) FROM word_written_forms WHERE verified_by IS NULL AND verified_at IS NULL") == 1)
            }
        }

        @Test("`legacy` cannot be used to skip verification, even by a super admin")
        func legacyStatus() async throws {
            try await API.run { api async throws in
                _ = try await api.importSeed()
                let root = try await api.signedIn(.superAdmin)
                #expect(try await root.send(.POST, "admin/words", API.word("new", status: "legacy"), expect: .unprocessableEntity).issues == ["writtenForms[0].verificationStatus": "invalid_value"])
                let word = try #require(try await root.send(.GET, "admin/words?q=vegetables.carrot", schema: "WordPage").items.first)
                let path = "admin/words/\(word["id"]!)"
                var input = word.filter { ["writtenForms", "translations", "categoryIds", "audioAssetId", "visual"].contains($0.key) }
                input["notes"] = "Checked"
                // The seed recording is not uploaded yet, but the word already uses it, so it may stay.
                try await root.send(.PATCH, path, input, schema: "Word", ifMatch: "\"1\"")
                input["writtenForms"] = [["script": "Latn", "value": "changed", "verificationStatus": "legacy"]]
                try await root.send(.PATCH, path, input, ifMatch: "\"2\"", expect: .unprocessableEntity)
            }
        }

        @Test("Search, filters and stable paging over the 61 seed words")
        func search() async throws {
            try await API.run { api async throws in
                _ = try await api.importSeed()
                let editor = try await api.signedIn(.contentEditor)
                var ids: [String] = [], cursor: String?
                repeat {
                    let page = try await editor.send(.GET, "admin/words?limit=25" + (cursor.map { "&cursor=\($0)" } ?? ""), schema: "WordPage")
                    ids += page.items.compactMap { $0["id"] as? String }
                    cursor = page.json["nextCursor"] as? String
                } while cursor != nil && ids.count < 200
                #expect(ids.count == 61 && Set(ids).count == 61)

                func keys(_ query: String) async throws -> Set<String> {
                    Set(try await editor.send(.GET, "admin/words?limit=200&\(query)", schema: "WordPage").items.compactMap { $0["legacyKey"] as? String })
                }
                #expect(try await keys("q=BRINJ") == ["vegetables.brinjal"]) // translation
                #expect(try await keys("q=vaang") == ["vegetables.brinjal", "vegetables.tomato"]) // written form: Vaangan, Ruvaangan
                #expect(try await keys("q=colors.") == ["colors.black", "colors.blonde", "colors.green", "colors.red", "colors.white"]) // legacy key
                #expect(try await keys("q=%25").isEmpty) // wildcards are literal
                #expect(try await keys("q=_").isEmpty)
                let colors = UUIDv5.seedID(.category, "colors")
                #expect(try await keys("categoryId=\(colors)&q=re") == ["colors.green", "colors.red"])
                #expect(try await keys("status=archived").isEmpty)

                for bad in ["limit=0", "limit=201", "limit=x", "cursor=!!", "cursor=e30", "categoryId=x", "status=x"] {
                    try await editor.send(.GET, "admin/words?\(bad)", expect: .badRequest)
                }
            }
        }

        @Test("An archived word stays archived until it is set back to draft")
        func archiving() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let path = "admin/words/\(try await editor.send(.POST, "admin/words", API.word("a"), schema: "Word", expect: .created).id)"
                func status(_ input: [String: Any], _ etag: String) async throws -> String? {
                    try await editor.send(.PATCH, path, input, schema: "Word", ifMatch: etag).json["status"] as? String
                }
                #expect(try await status(API.word("a").setting("status", "archived"), "\"1\"") == "archived")
                #expect(try await status(API.word("b"), "\"2\"") == "archived")
                #expect(try await status(API.word("b").setting("status", "draft"), "\"3\"") == "draft")
                try await api.sql.raw("UPDATE words SET status = 'published'").run()
                #expect(try await status(API.word("c"), "\"4\"") == "draft") // changed since publication
            }
        }
    }

    @Suite("Categories")
    struct CategoryTests {
        @Test("Create, edit, position conflicts and reorder")
        func lifecycle() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                var ids: [String] = []
                for (index, title) in ["A", "B", "C"].enumerated() {
                    ids.append(try await editor.send(.POST, "admin/categories", API.category(title, index), schema: "Category", expect: .created).id)
                }
                #expect(try await editor.send(.POST, "admin/categories", API.category("D", 1), expect: .conflict).issues == ["sortOrder": "invalid_value"])
                #expect(try await editor.send(.POST, "admin/categories", API.category("", -1), expect: .unprocessableEntity).issues == ["title": "required", "sortOrder": "invalid_value"])
                try await editor.send(.PATCH, "admin/categories/\(ids[0])", API.category("A2", 0), schema: "Category", ifMatch: "\"1\"")
                try await editor.send(.PATCH, "admin/categories/\(ids[0])", API.category("A3", 0), ifMatch: "\"1\"", expect: .preconditionFailed)
                try await editor.send(.PATCH, "admin/categories/\(ids[0])", API.category("A3", 0), expect: .preconditionRequired)

                let order = [ids[2], ids[1], ids[0]]
                let reordered = try await editor.send(.POST, "admin/categories/reorder", ["categoryIds": order], schema: "[Category]")
                #expect(reordered.array.compactMap { $0["id"] as? String } == order)
                #expect(reordered.array.compactMap { $0["revision"] as? Int } == [2, 1, 3]) // B did not move
                try await editor.send(.POST, "admin/categories/reorder", ["categoryIds": [ids[0]]], expect: .conflict)
                #expect(try await editor.send(.POST, "admin/categories/reorder", ["categoryIds": [ids[0], ids[0], PermissionTests.id]], expect: .unprocessableEntity).issues
                    == ["categoryIds[1]": "invalid_value", "categoryIds[2]": "broken_reference"])
                try await editor.send(.GET, "admin/categories/\(ids[1])", schema: "Category")
                #expect(try await editor.send(.GET, "admin/categories", schema: "[Category]").array.compactMap { $0["sortOrder"] as? Int } == [0, 1, 2])
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE action = 'category.reordered'") == 1)
            }
        }
    }

    @Suite("Lessons and learning paths")
    struct LessonTests {
        @Test("Create and replace a lesson; word order and exercise settings survive")
        func lessonLifecycle() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                var words: [String] = []
                for i in 0..<3 { words.append(try await editor.send(.POST, "admin/words", API.word("w\(i)"), schema: "Word", expect: .created).id) }
                let steps: [[String: Any]] = [
                    ["type": "listenAndIdentify", "questionCount": 3, "difficulty": "beginner", "answerChoiceCount": 4, "modes": ["words"], "config": ["maxReplays": 3]],
                    ["type": "quickChallenge", "questionCount": 1, "difficulty": "advanced", "config": ["timeLimitSeconds": NSNull()]],
                    ["type": "listenAndIdentify", "questionCount": 2, "difficulty": "beginner", "config": ["maxReplays": 3]],
                ]
                let input: [String: Any] = ["title": "L", "wordIds": [words[2], words[0]], "exerciseSequence": steps]
                let lesson = try await editor.send(.POST, "admin/lessons", input, schema: "Lesson", expect: .created)
                #expect(lesson.json["wordIds"] as? [String] == [words[2], words[0]] && lesson.json["entitlement"] as? String == "free")
                #expect(lesson.json["exerciseSequence"] as? NSArray == (steps as NSArray))
                #expect(try await api.count("SELECT count(*) FROM exercise_configurations") == 2) // equal settings are shared

                let updated = try await editor.send(.PATCH, "admin/lessons/\(lesson.id)", input.setting("wordIds", words).setting("entitlement", "plus"), schema: "Lesson", ifMatch: lesson.etag)
                #expect(updated.json["wordIds"] as? [String] == words && updated.json["entitlement"] as? String == "plus")
                try await editor.send(.PATCH, "admin/lessons/\(lesson.id)", input, ifMatch: "\"1\"", expect: .preconditionFailed)
                #expect(try await editor.send(.GET, "admin/lessons?status=draft", schema: "[Lesson]").array.count == 1)
                #expect(try await editor.send(.GET, "admin/lessons?status=archived", schema: "[Lesson]").array.isEmpty)
            }
        }

        @Test("Invalid lessons are refused with the exact field")
        func lessonValidation() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let missing = PermissionTests.id
                func step(_ type: String, _ config: [String: Any], count: Int = 1) -> [String: Any] { ["type": type, "questionCount": count, "difficulty": "beginner", "config": config] }
                let input: [String: Any] = [
                    "title": "L", "wordIds": [missing], "categoryId": missing, "rewardConfigurationId": missing,
                    "exerciseSequence": [
                        step("listenAndIdentify", ["maxReplays": 11], count: 21), step("wordDiscovery", ["surprise": 1]), step("memoryMatching", ["pairCount": 2.5]),
                        step("reviewChallenge", ["sourceLessonIds": [missing], "weakWordsOnly": "yes"]), step("wordRecognition", ["promptScript": "Cyrl"]),
                    ],
                ]
                #expect(try await editor.send(.POST, "admin/lessons", input, expect: .unprocessableEntity).issues == [
                    "wordIds[0]": "broken_reference", "categoryId": "broken_reference", "rewardConfigurationId": "broken_reference",
                    "exerciseSequence[0].questionCount": "invalid_value", "exerciseSequence[0].config.maxReplays": "invalid_value",
                    "exerciseSequence[1].config.surprise": "invalid_value", "exerciseSequence[2].config.pairCount": "invalid_value",
                    "exerciseSequence[3].config.sourceLessonIds[0]": "broken_reference", "exerciseSequence[3].config.weakWordsOnly": "invalid_value",
                    "exerciseSequence[4].config.promptScript": "invalid_value",
                ])
                #expect(try await editor.send(.POST, "admin/lessons", API.lesson("L", words: []), expect: .unprocessableEntity).issues == ["wordIds": "required"])
                let unknown = API.lesson("L", words: [missing]).setting("exerciseSequence", [step("karaoke", [:])])
                #expect(try await editor.send(.POST, "admin/lessons", unknown, expect: .unprocessableEntity).issues == ["exerciseSequence[0].type": "invalid_value"])
            }
        }

        @Test("Replacing a learning path keeps, adds, moves and removes units and lessons")
        func learningPath() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                let word = try await editor.send(.POST, "admin/words", API.word("w"), schema: "Word", expect: .created).id
                let category = try await editor.send(.POST, "admin/categories", API.category("C", 0), schema: "Category", expect: .created).id
                var lessons: [String] = []
                for i in 0..<3 { lessons.append(try await editor.send(.POST, "admin/lessons", API.lesson("L\(i)", words: [word]), schema: "Lesson", expect: .created).id) }
                func unit(_ title: String, _ lessons: [String], id: String? = nil) -> [String: Any] {
                    var unit: [String: Any] = ["title": title, "categoryId": category, "lessonIds": lessons]
                    unit["id"] = id
                    return unit
                }
                let path = try await editor.send(.POST, "admin/learning-paths", ["title": "P", "units": [unit("U1", [lessons[0], lessons[1]]), unit("U2", [lessons[2]])]], schema: "LearningPath", expect: .created)
                let units = try #require(path.json["units"] as? [[String: Any]])
                let first = units[0]["id"] as! String, second = units[1]["id"] as! String

                // Swap units, move a lesson across, reverse, drop one lesson, add a unit.
                let next: [String: Any] = ["title": "P2", "units": [unit("U2", [lessons[1], lessons[2]], id: second), unit("New", []), unit("U1", [], id: first)]]
                let replaced = try await editor.send(.PUT, "admin/learning-paths/\(path.id)", next, schema: "LearningPath", ifMatch: path.etag)
                let after = try #require(replaced.json["units"] as? [[String: Any]])
                #expect(after.map { $0["title"] as? String } == ["U2", "New", "U1"] && after[0]["id"] as? String == second && after[2]["id"] as? String == first)
                #expect(after[0]["lessonIds"] as? [String] == [lessons[1], lessons[2]])
                #expect(try await api.count("SELECT count(*) FROM lessons WHERE unit_id IS NULL AND unit_sort_order IS NULL") == 1)

                // Remove a unit that still holds lessons.
                try await editor.send(.PUT, "admin/learning-paths/\(path.id)", ["title": "P3", "units": [unit("U1", [lessons[0]], id: first)]], schema: "LearningPath", ifMatch: "\"2\"")
                #expect(try await api.count("SELECT count(*) FROM learning_path_units") == 1)
                try await editor.send(.PUT, "admin/learning-paths/\(path.id)", next, ifMatch: "\"2\"", expect: .preconditionFailed)

                let bad: [String: Any] = ["title": "Q", "units": [unit("X", [lessons[0], lessons[1], lessons[1]], id: first)]]
                #expect(try await editor.send(.POST, "admin/learning-paths", bad, expect: .unprocessableEntity).issues
                    == ["units[0].id": "broken_reference", "units[0].lessonIds[0]": "invalid_value", "units[0].lessonIds[2]": "invalid_value"])
                try await editor.send(.GET, "admin/learning-paths/\(path.id)", schema: "LearningPath")
                #expect(try await editor.send(.GET, "admin/learning-paths", schema: "[LearningPath]").array.count == 1)
            }
        }
    }

    @Suite("Seed import and commands")
    struct SeedTests {
        @Test("Imports 61/6/12/61 as drafts, exactly as in the package; dashboard counts are real")
        func importsPackage() async throws {
            try await API.run { api async throws in
                let result = try await api.importSeed()
                #expect(result.counts.allSatisfy { $0.1.existing == 0 } && result.pendingAssets == 61)
                #expect(try await api.count("SELECT count(*) FROM assets WHERE legacy_key LIKE 'SoundResource/%.mp3'") == 61)
                let editor = try await api.signedIn(.contentEditor)
                let dashboard = try await editor.send(.GET, "admin/dashboard", schema: "Dashboard").json
                #expect(dashboard["wordCount"] as? Int == 61 && dashboard["categoryCount"] as? Int == 6 && dashboard["lessonCount"] as? Int == 12)
                #expect(dashboard["draftChangeCount"] as? Int == 80 && dashboard["assetsPendingCount"] as? Int == 61 && dashboard["activeVersion"] is NSNull)

                let package = try JSONSerialization.jsonObject(with: Data(contentsOf: Contract.contractsDir.appending(path: "seed/content-package.json"))) as! [String: Any]
                func comparable(_ value: Any?) -> NSArray {
                    let ignored = ["status", "updatedAt"]
                    let rows = (value as? [[String: Any]] ?? []).map { $0.filter { !ignored.contains($0.key) } }
                    return rows.sorted { ($0["id"] as! String) < ($1["id"] as! String) } as NSArray
                }
                #expect(try await comparable(editor.send(.GET, "admin/words?limit=200", schema: "WordPage").items) == comparable(package["words"]))
                #expect(try await comparable(editor.send(.GET, "admin/categories", schema: "[Category]").array) == comparable(package["categories"]))
                #expect(try await comparable(editor.send(.GET, "admin/learning-paths", schema: "[LearningPath]").array) == comparable(package["learningPaths"]))
                let lessons = try await editor.send(.GET, "admin/lessons", schema: "[Lesson]").array
                #expect(comparable(lessons) == comparable(package["lessons"]))
                #expect(lessons.map { $0["id"] as? String } == (package["lessons"] as! [[String: Any]]).map { $0["id"] as? String }) // learning order
                #expect(try await api.count("SELECT count(*) FROM audit_logs WHERE actor_type = 'command' AND action LIKE '%.imported'") == 61 + 1 + 6 + 61 + 12 + 1 + 7 + 2)
            }
        }

        @Test("Running it again changes nothing and never overwrites an editor's work")
        func isIdempotent() async throws {
            try await API.run { api async throws in
                let editor = try await api.signedIn(.contentEditor)
                try await editor.send(.POST, "admin/categories", API.category("Editor's own", 0), schema: "Category", expect: .created) // takes a seed position
                _ = try await api.importSeed()
                #expect(try await editor.send(.GET, "admin/categories", schema: "[Category]").array.count == 7)
                let id = UUIDv5.seedID(.word, "colors.red").uuidString.lowercased()
                try await editor.send(.PATCH, "admin/words/\(id)", API.word("edited"), schema: "Word", ifMatch: "\"1\"")
                let auditBefore = try await api.count("SELECT count(*) FROM audit_logs")
                let again = try await api.importSeed()
                #expect(again.counts.allSatisfy { $0.1.created == 0 })
                #expect(try await api.count("SELECT count(*) FROM audit_logs") == auditBefore)
                #expect(try await editor.send(.GET, "admin/words/\(id)", schema: "Word").json["revision"] as? Int == 2)
            }
        }
    }
}
