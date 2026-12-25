import Foundation

/// Reads the bundled legacy content (`Learning/Content/*.json`, 61 words, 12 lessons) and maps it
/// into the domain model with the deterministic IDs of ADR-0003.
///
/// This is the first-install seed until the backend publishes `contracts/seed` (Backend B2); the
/// legacy files themselves are never modified (see `ContentInventoryTests`).
struct LegacyContentSource {
    func load(bundle: Bundle = .main) throws -> LearningContent {
        try load(files: LegacyContentFiles { name in
            let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Content")
                ?? bundle.url(forResource: name, withExtension: "json")
            guard let url else { throw ContentError.missingFile(name) }
            return try Data(contentsOf: url)
        })
    }

    func load(directory: URL) throws -> LearningContent {
        try load(files: LegacyContentFiles { name in
            let url = directory.appendingPathComponent(name).appendingPathExtension("json")
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw ContentError.missingFile(name)
            }
            return try Data(contentsOf: url)
        })
    }

    func load(files: LegacyContentFiles) throws -> LearningContent {
        let lexicon = try decode(LegacyLexiconFile.self, from: try files.data("lexicon"), file: "lexicon")
        let curriculum = try decode(LegacyCurriculumFile.self, from: try files.data("curriculum"), file: "curriculum")
        let configuration = try AppContentConfiguration.decode(
            features: try files.data("features"),
            economy: try files.data("economy"),
            entitlements: try files.data("entitlements")
        )

        var words: [LexiconWord] = []
        var idsByKey: [String: UUID] = [:]
        var assets: [UUID: ContentAsset] = [:]
        for legacy in lexicon.words {
            if legacy.id.isEmpty || legacy.english.isEmpty || legacy.kashmiriRoman.isEmpty
                || legacy.audio.isEmpty || legacy.visual.value.isEmpty {
                throw ContentError.invalidWord(legacy.id)
            }
            if idsByKey[legacy.id] != nil {
                throw ContentError.duplicateWord(legacy.id)
            }
            let id = SeedIdentity.id(.word, legacy.id)
            let audioId = SeedIdentity.id(.asset, legacy.audio)
            idsByKey[legacy.id] = id
            assets[audioId] = ContentAsset(id: audioId, kind: .audio, byteSize: nil, sha256: nil, bundlePath: legacy.audio)
            words.append(LexiconWord(
                id: id,
                legacyKey: legacy.id,
                categoryKey: legacy.category,
                english: legacy.english,
                writtenForms: [
                    Contract.WrittenForm(script: .latin, value: legacy.kashmiriRoman, verificationStatus: .legacy)
                ],
                audioAssetId: audioId,
                visual: legacy.visual
            ))
        }

        if curriculum.courses.isEmpty {
            throw ContentError.emptyCurriculum
        }
        var lessonKeys = Set<String>()
        var courses: [CurriculumCourse] = []
        for course in curriculum.courses {
            if course.units.isEmpty {
                throw ContentError.emptyCurriculum
            }
            var units: [CurriculumUnit] = []
            for unit in course.units {
                if unit.entitlement != "free" && unit.entitlement != "plus" {
                    throw ContentError.invalidEntitlement(unit.id)
                }
                if unit.lessons.isEmpty {
                    throw ContentError.emptyCurriculum
                }
                var lessons: [CurriculumLesson] = []
                for lesson in unit.lessons {
                    if !lessonKeys.insert(lesson.id).inserted {
                        throw ContentError.duplicateLesson(lesson.id)
                    }
                    if lesson.exerciseCount < 1 || lesson.wordIds.isEmpty {
                        throw ContentError.invalidLesson(lesson.id)
                    }
                    let wordIds = try lesson.wordIds.map { key in
                        guard let id = idsByKey[key] else { throw ContentError.unknownWord(key) }
                        return id
                    }
                    lessons.append(CurriculumLesson(
                        id: SeedIdentity.id(.lesson, lesson.id),
                        legacyKey: lesson.id,
                        title: lesson.title,
                        wordIds: wordIds,
                        exerciseCount: lesson.exerciseCount,
                        entitlement: unit.entitlement
                    ))
                }
                let categoryId = SeedIdentity.id(.category, unit.id)
                units.append(CurriculumUnit(
                    id: SeedIdentity.id(.unit, unit.id),
                    legacyKey: unit.id,
                    categoryId: categoryId,
                    title: unit.title,
                    symbolName: unit.symbolName,
                    sceneKey: unit.id,
                    lessons: lessons
                ))
            }
            courses.append(CurriculumCourse(
                id: SeedIdentity.id(.course, course.id),
                legacyKey: course.id,
                title: course.title,
                units: units
            ))
        }

        return LearningContent(
            contentVersion: 0,
            words: words,
            courses: courses,
            assets: assets,
            features: configuration.features,
            economy: configuration.economy,
            entitlements: configuration.entitlements
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data, file: String) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ContentError.invalidJSON(file, error.localizedDescription)
        }
    }
}

/// Reads one legacy JSON file by name (`lexicon`, `curriculum`, `features`, `economy`, `entitlements`).
struct LegacyContentFiles {
    var data: (String) throws -> Data
}

/// Client configuration that is not part of a content package: feature flags, reward economy and
/// entitlements. Bundled today; served by `/v1/config/*` once the backend exists (M2).
struct AppContentConfiguration: Equatable, Sendable {
    var features: FeatureFlags
    var economy: EconomyConfig
    var entitlements: EntitlementsConfig

    static func decode(features: Data, economy: Data, entitlements: Data) throws -> AppContentConfiguration {
        func decode<T: Decodable>(_ type: T.Type, _ data: Data, _ file: String) throws -> T {
            do {
                return try JSONDecoder().decode(type, from: data)
            } catch {
                throw ContentError.invalidJSON(file, error.localizedDescription)
            }
        }
        return AppContentConfiguration(
            features: try decode(FeatureFlags.self, features, "features"),
            economy: try decode(EconomyConfig.self, economy, "economy"),
            entitlements: try decode(EntitlementsConfig.self, entitlements, "entitlements")
        )
    }

    static func bundled(_ bundle: Bundle = .main) throws -> AppContentConfiguration {
        func data(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Content") else {
                throw ContentError.missingFile(name)
            }
            return try Data(contentsOf: url)
        }
        return try decode(features: try data("features"), economy: try data("economy"), entitlements: try data("entitlements"))
    }
}

// MARK: - Legacy wire format (V2 bundled JSON)

struct LegacyLexiconFile: Codable {
    var words: [LegacyWord]
}

struct LegacyWord: Codable {
    var id: String
    var category: String
    var english: String
    var kashmiriRoman: String
    var kashmiriScript: String?
    var audio: String
    var visual: WordVisual
}

struct LegacyCurriculumFile: Codable {
    var courses: [LegacyCourse]
}

struct LegacyCourse: Codable {
    var id: String
    var title: String
    var units: [LegacyUnit]
}

struct LegacyUnit: Codable {
    var id: String
    var title: String
    var entitlement: String
    var symbolName: String
    var lessons: [LegacyLesson]
}

struct LegacyLesson: Codable {
    var id: String
    var title: String
    var wordIds: [String]
    var exerciseCount: Int
}
