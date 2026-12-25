import XCTest
@testable import KashirWords

/// Contract decoding, seed identity and the package → domain mapping (iOS M1).
///
/// Fixtures below use only values copied from docs/CONTENT_INVENTORY.md (contracts/README rule 6).
/// They are iOS-local stand-ins until the backend publishes `contracts/examples/` (Backend M1);
/// `testEveryContractExampleDecodes` picks those up automatically once they exist.
final class ContentContractTests: XCTestCase {

    // MARK: - ADR-0003 identities

    func testUUIDv5MatchesTheRFCVectorAndPythonReferenceValues() {
        let dns = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
        XCTAssertEqual(UUID.v5(namespace: dns, name: "www.example.com").uuidString.lowercased(),
                       "2ed6657d-e927-568b-95e1-2665a8aea6a2")
        // Values computed independently with Python's uuid.uuid5 and the ADR-0003 namespace.
        let expected: [(SeedIdentity.Kind, String, String)] = [
            (.word, "vegetables.brinjal", "910c9ba8-1945-5240-b5a2-c05472e4e571"),
            (.word, "animals.wolf", "1b8ba872-fd61-510b-8d87-1f9e59f6a8c6"),
            (.lesson, "vegetables-1", "deeb0660-d051-5b41-a23a-ec898ab21fb3"),
            (.category, "vegetables", "136ba0a1-9850-5ac7-8c88-155565da755a"),
            (.unit, "vegetables", "d1551da5-e254-5cd6-a9e3-25f7c7776756"),
            (.course, "kashmiri-basics", "15faf3ad-a58a-5dc3-8e7b-34f37f744367"),
            (.asset, "SoundResource/Vegetables/brinjal.mp3", "299ee0fe-064b-5e2e-9638-79f7f91fdbd0")
        ]
        for (kind, key, uuid) in expected {
            XCTAssertEqual(SeedIdentity.id(kind, key).uuidString.lowercased(), uuid, "\(kind):\(key)")
        }
    }

    func testLegacyContentUsesSeedIdentities() throws {
        let content = try LegacyContentSource().load(bundle: .main)
        XCTAssertEqual(content.contentVersion, 0)
        for word in content.words {
            XCTAssertEqual(word.id, SeedIdentity.id(.word, try XCTUnwrap(word.legacyKey)))
        }
        for lesson in content.allLessons {
            XCTAssertEqual(lesson.id, SeedIdentity.id(.lesson, try XCTUnwrap(lesson.legacyKey)))
        }
        XCTAssertEqual(content.courses.map(\.id), [SeedIdentity.id(.course, "kashmiri-basics")])
        XCTAssertEqual(content.assets.count, 61)
        XCTAssertTrue(content.issues.isEmpty)
    }

    func testBundledRepositoryFallsBackToLegacyContentWithoutASeedPackage() throws {
        XCTAssertNil(Bundle.main.url(forResource: "package", withExtension: "json", subdirectory: "SeedContent"),
                     "contracts/seed is not bundled yet (Backend B2)")
        XCTAssertEqual(try BundledContentRepository().loadActiveContent(), try LegacyContentSource().load(bundle: .main))
    }

    // MARK: - Contract decoding and mapping

    func testContractPackageDecodesAndMapsWithUnsupportedContentSkipped() throws {
        let package = try JSONDecoder().decode(Contract.ContentPackage.self, from: Data(Self.packageJSON.utf8))
        XCTAssertEqual(package.version, 7)
        XCTAssertEqual(package.words.count, 5)
        XCTAssertEqual(package.lessons[0].exerciseSequence.map(\.type),
                       [.listenAndIdentify, .unsupported("rhymeTime"), .pictureRecognition])
        XCTAssertEqual(package.words[0].writtenForms[1].script.rawValue, "Zzzz", "unknown scripts decode")

        let content = try ContentPackageMapper().map(package, configuration: try AppContentConfiguration.bundled())
        XCTAssertEqual(content.contentVersion, 7)
        XCTAssertEqual(content.words.compactMap(\.legacyKey).sorted(), ["vegetables.brinjal", "vegetables.onion", "vegetables.peas"])
        XCTAssertNil(content.wordsById[w("vegetables.onion")]?.visual, "a word without a picture is kept, without one")

        let brinjal = try XCTUnwrap(content.wordsById[w("vegetables.brinjal")])
        XCTAssertEqual(brinjal.english, "Brinjal")
        XCTAssertEqual(brinjal.kashmiriRoman, "Vaangan")
        XCTAssertEqual(brinjal.writtenForms.map(\.script), [.latin], "unverified forms are never shown")
        XCTAssertEqual(brinjal.categoryKey, "vegetables")
        XCTAssertEqual(brinjal.visual, WordVisual(kind: .emoji, value: "🍆"))
        XCTAssertEqual(brinjal.audioAssetId, SeedIdentity.id(.asset, "SoundResource/Vegetables/brinjal.mp3"))

        let lesson = try XCTUnwrap(content.allLessons.first)
        XCTAssertEqual(lesson.legacyKey, "vegetables-1")
        XCTAssertEqual(lesson.wordIds, [w("vegetables.brinjal"), w("vegetables.onion"), w("vegetables.peas")])
        XCTAssertEqual(lesson.exerciseSequence.map(\.type), [.listenAndIdentify, .pictureRecognition])
        XCTAssertEqual(lesson.exerciseCount, 3)
        XCTAssertEqual(content.courses[0].units[0].sceneKey, "dalLake", "locationKey picks the map region")
        XCTAssertEqual(content.economy.xpPerCorrect, 12)
        XCTAssertEqual(content.economy.quickChallengeSeconds, 12, "client-only economy fields keep local values")

        let codes = Set(content.issues.map(\.code))
        XCTAssertEqual(codes, ["unpublished_word", "missing_written_form", "missing_visual",
                               "lesson_words_skipped", "unknown_exercise_type"])
        XCTAssertEqual(content.assets[SeedIdentity.id(.asset, "SoundResource/Vegetables/brinjal.mp3")]?.byteSize, 27376)
    }

    func testBrokenPackagesAreRejectedSoTheLastValidOneStays() throws {
        let configuration = try AppContentConfiguration.bundled()
        let valid = try JSONDecoder().decode(Contract.ContentPackage.self, from: Data(Self.packageJSON.utf8))

        var future = valid
        future.schemaVersion = Contract.supportedSchemaVersion + 1
        XCTAssertThrowsError(try ContentPackageMapper().map(future, configuration: configuration)) {
            XCTAssertEqual($0 as? ContentError, .unsupportedSchemaVersion(Contract.supportedSchemaVersion + 1))
        }

        var danglingWord = valid
        danglingWord.lessons[0].wordIds.append(w("not.in.package"))
        XCTAssertThrowsError(try ContentPackageMapper().map(danglingWord, configuration: configuration)) {
            XCTAssertEqual($0 as? ContentError, .unknownWord(w("not.in.package").uuidString))
        }

        var danglingLesson = valid
        danglingLesson.learningPaths[0].units[0].lessonIds.append(l("not-in-package"))
        XCTAssertThrowsError(try ContentPackageMapper().map(danglingLesson, configuration: configuration))

        var duplicate = valid
        duplicate.words.append(valid.words[0])
        XCTAssertThrowsError(try ContentPackageMapper().map(duplicate, configuration: configuration)) {
            XCTAssertEqual($0 as? ContentError, .duplicateWord(valid.words[0].id.uuidString))
        }
    }

    /// The backend will generate `contracts/seed` from the same legacy files (ADR-0003). Expressing
    /// the legacy content as a contract package and mapping it back must give the same domain
    /// content, so swapping the legacy source for the seed package changes nothing for learners.
    func testLegacyContentRoundTripsThroughTheContractPackage() throws {
        let legacy = try LegacyContentSource().load(bundle: .main)
        let package = Self.contractPackage(from: legacy)
        let wire = try JSONDecoder().decode(Contract.ContentPackage.self, from: try JSONEncoder().encode(package))
        let mapped = try ContentPackageMapper().map(
            wire,
            configuration: try AppContentConfiguration.bundled(),
            bundledAssetPaths: legacy.assets.compactMapValues(\.bundlePath)
        )

        XCTAssertTrue(mapped.issues.isEmpty, "\(mapped.issues)")
        XCTAssertEqual(mapped.words, legacy.words)
        XCTAssertEqual(mapped.assets, legacy.assets)
        XCTAssertEqual(mapped.economy, legacy.economy)
        XCTAssertEqual(mapped.courses.count, legacy.courses.count)
        for (a, b) in zip(mapped.courses[0].units, legacy.courses[0].units) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual(a.legacyKey, b.legacyKey)
            XCTAssertEqual(a.title, b.title)
            XCTAssertEqual(a.sceneKey, b.sceneKey)
            XCTAssertEqual(a.lessons.map(\.id), b.lessons.map(\.id))
            XCTAssertEqual(a.lessons.map(\.wordIds), b.lessons.map(\.wordIds))
            XCTAssertEqual(a.lessons.map(\.exerciseCount), b.lessons.map(\.exerciseCount))
            XCTAssertEqual(a.lessons.map(\.title), b.lessons.map(\.title))
        }
    }

    // MARK: - contracts/examples (shared golden fixtures)

    func testEveryContractExampleDecodes() throws {
        let examples = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // KashirWordsTests
            .deletingLastPathComponent()      // apps/ios
            .deletingLastPathComponent()      // apps
            .deletingLastPathComponent()      // repo root
            .appendingPathComponent("contracts/examples", isDirectory: true)
        let openAPI = examples.deletingLastPathComponent().appendingPathComponent("openapi.yaml")
        XCTAssertTrue(FileManager.default.fileExists(atPath: openAPI.path),
                      "Tests must be able to read the repository's contracts/ folder: \(openAPI.path)")
        let files = (try? FileManager.default.contentsOfDirectory(at: examples, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "json" } ?? []
        guard !files.isEmpty else {
            throw XCTSkip("contracts/examples/ does not exist yet (Backend M1); iOS-local fixtures cover decoding")
        }
        // Fixtures are named `<SchemaName>--<variant>.json` (contracts/examples/README.md).
        let legacy = try LegacyContentSource().load(bundle: .main)
        let bundled = BundledAssetIndex(bundle: .main, content: legacy)
        let configuration = try AppContentConfiguration.bundled(.main)
        let decoders: [String: (Data) throws -> Void] = [
            "ContentManifest": { data in
                let manifest = try JSONDecoder().decode(Contract.ContentManifest.self, from: data)
                // Seed recordings in a manifest must be the bundled MP3s, byte for byte.
                for asset in manifest.assets where bundled.urls[asset.id] != nil {
                    XCTAssertNotNil(bundled.url(for: asset.id, sha256: asset.sha256), "asset \(asset.id) hash differs from the bundled MP3")
                }
            },
            "ContentPackage": { data in
                let package = try JSONDecoder().decode(Contract.ContentPackage.self, from: data)
                let content = try ContentPackageMapper().map(package, configuration: configuration)
                XCTAssertFalse(content.words.isEmpty)
                for word in content.words {
                    if let key = word.legacyKey { XCTAssertEqual(word.id, SeedIdentity.id(.word, key), key) }
                }
                for lesson in content.allLessons {
                    if let key = lesson.legacyKey { XCTAssertEqual(lesson.id, SeedIdentity.id(.lesson, key), key) }
                }
            },
            "Word": { _ = try JSONDecoder().decode(Contract.Word.self, from: $0) },
            "Category": { _ = try JSONDecoder().decode(Contract.Category.self, from: $0) },
            "Lesson": { _ = try JSONDecoder().decode(Contract.Lesson.self, from: $0) },
            "LearningPath": { _ = try JSONDecoder().decode(Contract.LearningPath.self, from: $0) },
            "Asset": { _ = try JSONDecoder().decode(Contract.Asset.self, from: $0) },
            "RewardConfiguration": { _ = try JSONDecoder().decode(Contract.RewardConfiguration.self, from: $0) },
            "Error": { _ = try JSONDecoder().decode(Contract.ErrorBody.self, from: $0) }
        ]
        var decoded = 0
        for file in files {
            let data = try Data(contentsOf: file)
            XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data), file.lastPathComponent)
            let schema = file.deletingPathExtension().lastPathComponent.components(separatedBy: "--")[0]
            if let decode = decoders[schema] {
                XCTAssertNoThrow(try decode(data), file.lastPathComponent)
                decoded += 1
            }
        }
        XCTAssertGreaterThan(decoded, 0, "no example matched a schema iOS decodes")
    }

    // MARK: - Fixtures

    static func contractPackage(from content: LearningContent) -> Contract.ContentPackage {
        let units = content.courses[0].units
        return Contract.ContentPackage(
            version: 1,
            schemaVersion: 1,
            words: content.words.map { word in
                Contract.Word(
                    id: word.id, legacyKey: word.legacyKey, schemaVersion: 1, status: .published,
                    writtenForms: word.writtenForms,
                    translations: [Contract.Translation(language: "en", value: word.english)],
                    notes: nil,
                    categoryIds: [SeedIdentity.id(.category, word.categoryKey)],
                    audioAssetId: word.audioAssetId, imageAssetIds: [], primaryImageAssetId: nil,
                    visual: word.visual.map { Contract.Visual(kind: $0.kind.rawValue, value: $0.value) },
                    revision: 1, updatedAt: nil
                )
            },
            categories: units.enumerated().map { index, unit in
                Contract.Category(id: unit.categoryId, legacyKey: unit.legacyKey, title: unit.title, description: nil,
                                  themeKey: nil, illustrationAssetId: nil, sortOrder: index, status: .published)
            },
            learningPaths: content.courses.map { course in
                Contract.LearningPath(id: course.id, legacyKey: course.legacyKey, title: course.title,
                                      units: course.units.enumerated().map { index, unit in
                    Contract.LearningPathUnit(id: unit.id, title: unit.title, categoryId: unit.categoryId,
                                              locationKey: nil, lessonIds: unit.lessons.map(\.id), sortOrder: index)
                })
            },
            lessons: content.allLessons.map { lesson in
                Contract.Lesson(
                    id: lesson.id, legacyKey: lesson.legacyKey, title: lesson.title, categoryId: nil,
                    wordIds: lesson.wordIds,
                    exerciseSequence: [Contract.ExerciseStep(type: .listenAndIdentify, questionCount: lesson.exerciseCount,
                                                             difficulty: "beginner", answerChoiceCount: nil, modes: nil, config: nil)],
                    rewardConfigurationId: nil, entitlement: lesson.entitlement, status: .published, revision: 1
                )
            },
            rewardConfigurations: [Contract.RewardConfiguration(
                id: UUID(), xpPerCorrect: content.economy.xpPerCorrect,
                perfectLessonBonus: content.economy.perfectLessonBonus, reviewBonus: content.economy.reviewBonus,
                replayXpScale: content.economy.replayXpScale,
                starThresholds: content.economy.starThresholds.map {
                    Contract.StarThreshold(minimumAccuracy: $0.minimumAccuracy, stars: $0.stars)
                },
                dailyGoalOptions: content.economy.dailyGoalOptions
            )],
            assets: nil
        )
    }

    static var packageJSON: String {
        let brinjalAudio = SeedIdentity.id(.asset, "SoundResource/Vegetables/brinjal.mp3")
        let veg = SeedIdentity.id(.category, "vegetables")
        func word(_ key: String, english: String, forms: String, visual: String, status: String = "published") -> String {
            """
            {"id":"\(w(key))","legacyKey":"\(key)","schemaVersion":1,"status":"\(status)","writtenForms":\(forms),
             "translations":[{"language":"en","value":"\(english)"}],"categoryIds":["\(veg)"],
             "audioAssetId":"\(SeedIdentity.id(.asset, "SoundResource/Vegetables/\(english.lowercased()).mp3"))",
             "imageAssetIds":[],"visual":\(visual),"revision":3,"futureField":true}
            """
        }
        let words = [
            word("vegetables.brinjal", english: "Brinjal",
                 forms: #"[{"script":"Latn","value":"Vaangan","verificationStatus":"legacy"},{"script":"Zzzz","value":"Vaangan","verificationStatus":"unverified"}]"#,
                 visual: #"{"kind":"emoji","value":"🍆"}"#),
            word("vegetables.carrot", english: "Carrot",
                 forms: #"[{"script":"Latn","value":"Gaazri","verificationStatus":"unverified"}]"#,
                 visual: #"{"kind":"emoji","value":"🥕"}"#),
            word("vegetables.capsicum", english: "Capsicum",
                 forms: #"[{"script":"Latn","value":"Shimla Marchivangun","verificationStatus":"legacy"}]"#,
                 visual: #"{"kind":"emoji","value":"🫑"}"#, status: "draft"),
            word("vegetables.onion", english: "Onion",
                 forms: #"[{"script":"Latn","value":"Gandi","verificationStatus":"legacy"}]"#, visual: "null"),
            word("vegetables.peas", english: "Peas",
                 forms: #"[{"script":"Latn","value":"Mattar","verificationStatus":"legacy"}]"#,
                 visual: #"{"kind":"emoji","value":"🟢"}"#)
        ]
        let lessonWords = ["vegetables.brinjal", "vegetables.carrot", "vegetables.capsicum", "vegetables.onion", "vegetables.peas"]
            .map { "\"\(w($0))\"" }.joined(separator: ",")
        return """
        {"version":7,"schemaVersion":1,
         "words":[\(words.joined(separator: ","))],
         "categories":[{"id":"\(veg)","legacyKey":"vegetables","title":"Vegetables","themeKey":"chinarGarden","sortOrder":0,"status":"published"}],
         "learningPaths":[{"id":"\(SeedIdentity.id(.course, "kashmiri-basics"))","legacyKey":"kashmiri-basics","title":"Kashmiri Basics",
           "units":[{"id":"\(veg)","title":"Vegetables","categoryId":"\(veg)","locationKey":"dalLake","lessonIds":["\(l("vegetables-1"))"],"sortOrder":0}]}],
         "lessons":[{"id":"\(l("vegetables-1"))","legacyKey":"vegetables-1","title":"In the garden","wordIds":[\(lessonWords)],
           "exerciseSequence":[{"type":"listenAndIdentify","questionCount":2,"difficulty":"beginner"},
                               {"type":"rhymeTime","questionCount":3,"difficulty":"beginner","config":{"anything":[1,"two",null]}},
                               {"type":"pictureRecognition","questionCount":1,"difficulty":"beginner","modes":["pictures"]}],
           "entitlement":"free","status":"published","revision":2}],
         "rewardConfigurations":[{"id":"\(UUID(uuidString: "00000000-0000-4000-8000-000000000001")!)","xpPerCorrect":12,"perfectLessonBonus":15,
           "starThresholds":[{"minimumAccuracy":0,"stars":1},{"minimumAccuracy":0.6,"stars":2},{"minimumAccuracy":0.85,"stars":3}]}],
         "assets":[{"id":"\(brinjalAudio)","kind":"audio","mimeType":"audio/mpeg","byteSize":27376,"sha256":"bad3d7e0cf8d","version":1,"status":"ready"}]}
        """
    }
}
