import Foundation

struct ContentRepository {
    func load(bundle: Bundle = .main) throws -> LearningContent {
        try load(
            lexicon: try data(named: "lexicon", bundle: bundle),
            curriculum: try data(named: "curriculum", bundle: bundle),
            features: try data(named: "features", bundle: bundle),
            economy: try data(named: "economy", bundle: bundle),
            entitlements: try data(named: "entitlements", bundle: bundle)
        )
    }

    func load(directory: URL) throws -> LearningContent {
        try load(
            lexicon: try data(named: "lexicon", directory: directory),
            curriculum: try data(named: "curriculum", directory: directory),
            features: try data(named: "features", directory: directory),
            economy: try data(named: "economy", directory: directory),
            entitlements: try data(named: "entitlements", directory: directory)
        )
    }

    func load(
        lexicon lexiconData: Data,
        curriculum curriculumData: Data,
        features featuresData: Data,
        economy economyData: Data,
        entitlements entitlementsData: Data
    ) throws -> LearningContent {
        let lexicon = try decode(LexiconFile.self, from: lexiconData, file: "lexicon")
        let curriculum = try decode(CurriculumFile.self, from: curriculumData, file: "curriculum")
        let features = try decode(FeatureFlags.self, from: featuresData, file: "features")
        let economy = try decode(EconomyConfig.self, from: economyData, file: "economy")
        let entitlements = try decode(EntitlementsConfig.self, from: entitlementsData, file: "entitlements")

        var wordsById: [String: LexiconWord] = [:]
        wordsById.reserveCapacity(lexicon.words.count)
        for word in lexicon.words {
            if word.id.isEmpty || word.english.isEmpty || word.kashmiriRoman.isEmpty || word.audio.isEmpty || word.visual.value.isEmpty {
                throw ContentError.invalidWord(word.id)
            }
            if wordsById.updateValue(word, forKey: word.id) != nil {
                throw ContentError.duplicateWord(word.id)
            }
        }

        if curriculum.courses.isEmpty {
            throw ContentError.emptyCurriculum
        }

        var lessonIds = Set<String>()
        for course in curriculum.courses {
            if course.units.isEmpty {
                throw ContentError.emptyCurriculum
            }
            for unit in course.units {
                if unit.entitlement != "free" && unit.entitlement != "plus" {
                    throw ContentError.invalidEntitlement(unit.id)
                }
                if unit.lessons.isEmpty {
                    throw ContentError.emptyCurriculum
                }
                for lesson in unit.lessons {
                    if !lessonIds.insert(lesson.id).inserted {
                        throw ContentError.duplicateLesson(lesson.id)
                    }
                    if lesson.exerciseCount < 1 || lesson.wordIds.isEmpty {
                        throw ContentError.invalidLesson(lesson.id)
                    }
                    for wordId in lesson.wordIds where wordsById[wordId] == nil {
                        throw ContentError.unknownWord(wordId)
                    }
                }
            }
        }

        return LearningContent(
            words: lexicon.words,
            wordsById: wordsById,
            courses: curriculum.courses,
            features: features,
            economy: economy,
            entitlements: entitlements
        )
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data, file: String) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch let error as ContentError {
            throw error
        } catch {
            throw ContentError.invalidJSON(file, error.localizedDescription)
        }
    }

    private func data(named name: String, bundle: Bundle) throws -> Data {
        let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Content")
            ?? bundle.url(forResource: name, withExtension: "json")
        guard let url else { throw ContentError.missingFile(name) }
        return try Data(contentsOf: url)
    }

    private func data(named name: String, directory: URL) throws -> Data {
        let url = directory.appendingPathComponent(name).appendingPathExtension("json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ContentError.missingFile(name)
        }
        return try Data(contentsOf: url)
    }
}
