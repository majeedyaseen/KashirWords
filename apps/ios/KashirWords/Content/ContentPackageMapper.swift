import Foundation

/// Maps a published `Contract.ContentPackage` into the learner-facing domain model.
///
/// Policy:
/// - A *structurally broken* package (unsupported schema, duplicate IDs, references to words or
///   lessons that are not in the package) throws, so the caller keeps its last valid package.
/// - Content this build cannot show (unpublished items, words without an English translation
///   or a learner-visible written form, unknown exercise types) is skipped and reported in
///   `LearningContent.issues`, never shown half-built and never a crash.
/// - A word without a picture or recording is kept and reported: `ExerciseEngine` leaves it out of
///   the exercises that need the missing part.
struct ContentPackageMapper {
    func map(
        _ package: Contract.ContentPackage,
        configuration: AppContentConfiguration,
        bundledAssetPaths: [UUID: String] = [:]
    ) throws -> LearningContent {
        guard package.schemaVersion <= Contract.supportedSchemaVersion else {
            throw ContentError.unsupportedSchemaVersion(package.schemaVersion)
        }
        var issues: [ContentIssue] = []

        let categories = try unique(package.categories, id: \.id) { ContentError.duplicateEntity($0.uuidString) }
        let lessonsById = try unique(package.lessons, id: \.id) { ContentError.duplicateLesson($0.uuidString) }
        let packageWords = try unique(package.words, id: \.id) { ContentError.duplicateWord($0.uuidString) }

        var words: [LexiconWord] = []
        for word in package.words {
            if let learnerWord = learnerWord(word, categories: categories, issues: &issues) {
                words.append(learnerWord)
            }
        }
        let wordsById = Dictionary(uniqueKeysWithValues: words.map { ($0.id, $0) })

        var assets: [UUID: ContentAsset] = [:]
        for asset in package.assets ?? [] {
            assets[asset.id] = ContentAsset(
                id: asset.id,
                kind: asset.kind,
                byteSize: asset.byteSize,
                sha256: asset.sha256,
                bundlePath: bundledAssetPaths[asset.id]
            )
        }
        for (id, path) in bundledAssetPaths where assets[id] == nil {
            assets[id] = ContentAsset(id: id, kind: .audio, byteSize: nil, sha256: nil, bundlePath: path)
        }

        var courses: [CurriculumCourse] = []
        for path in package.learningPaths {
            var units: [CurriculumUnit] = []
            for unit in path.units.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                let category = categories[unit.categoryId]
                var lessons: [CurriculumLesson] = []
                for lessonId in unit.lessonIds {
                    guard let lesson = lessonsById[lessonId] else {
                        throw ContentError.unknownLesson(lessonId.uuidString)
                    }
                    if let mapped = try learnerLesson(lesson, packageWords: packageWords, wordsById: wordsById, issues: &issues) {
                        lessons.append(mapped)
                    }
                }
                guard !lessons.isEmpty else {
                    issues.append(ContentIssue(code: "empty_unit", entityId: unit.id, message: "Unit \(unit.title) has no playable lessons"))
                    continue
                }
                units.append(CurriculumUnit(
                    id: unit.id,
                    legacyKey: category?.legacyKey,
                    categoryId: unit.categoryId,
                    title: unit.title,
                    symbolName: "leaf.fill",
                    sceneKey: unit.locationKey ?? category?.themeKey ?? category?.legacyKey ?? "",
                    lessons: lessons
                ))
            }
            if !units.isEmpty {
                courses.append(CurriculumCourse(id: path.id, legacyKey: path.legacyKey, title: path.title, units: units))
            }
        }
        if courses.isEmpty {
            throw ContentError.emptyCurriculum
        }

        let rewards = Dictionary(package.rewardConfigurations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let defaultReward = package.rewardConfigurations.first { $0.key == "default" } ?? package.rewardConfigurations.first
        let defaultEconomy = economy(from: defaultReward, fallback: configuration.economy)
        var lessonEconomies: [UUID: EconomyConfig] = [:]
        for lesson in package.lessons {
            guard let id = lesson.rewardConfigurationId, id != defaultReward?.id else { continue }
            if let reward = rewards[id] {
                lessonEconomies[lesson.id] = economy(from: reward, fallback: configuration.economy)
            } else {
                issues.append(ContentIssue(code: "unknown_reward_configuration", entityId: lesson.id, message: "Uses the default reward configuration"))
            }
        }

        return LearningContent(
            contentVersion: package.version,
            words: words,
            wordsById: wordsById,
            courses: courses,
            assets: assets,
            features: package.features.map(FeatureFlags.init(published:)) ?? configuration.features,
            economy: defaultEconomy,
            lessonEconomies: lessonEconomies,
            entitlements: configuration.entitlements,
            issues: issues
        )
    }

    private func learnerWord(
        _ word: Contract.Word,
        categories: [UUID: Contract.Category],
        issues: inout [ContentIssue]
    ) -> LexiconWord? {
        func skip(_ code: String, _ message: String) -> LexiconWord? {
            issues.append(ContentIssue(code: code, entityId: word.id, message: message))
            return nil
        }
        guard word.status == .published else {
            return skip("unpublished_word", "Word is \(word.status.rawValue)")
        }
        guard let english = word.translations.first(where: { $0.language == "en" || $0.language.hasPrefix("en-") })?.value,
              !english.isEmpty else {
            return skip("missing_translation", "Word has no English translation")
        }
        let forms = word.writtenForms.filter { $0.verificationStatus.isLearnerVisible && !$0.value.isEmpty }
        guard forms.contains(where: { LexiconWord.scriptPreference.contains($0.script) }) else {
            return skip("missing_written_form", "Word has no learner-visible form in a supported script")
        }
        // A word without a picture or recording is still taught, by the exercises that don't need it.
        var visual: WordVisual?
        if let given = word.visual, let kind = VisualKind(rawValue: given.kind), !given.value.isEmpty {
            visual = WordVisual(kind: kind, value: given.value)
        } else {
            issues.append(ContentIssue(code: "missing_visual", entityId: word.id, message: "Word has no supported visual"))
        }
        if word.audioAssetId == nil {
            issues.append(ContentIssue(code: "missing_audio", entityId: word.id, message: "Word has no pronunciation audio"))
        }
        let category = word.categoryIds.lazy.compactMap { categories[$0] }.first
        return LexiconWord(
            id: word.id,
            legacyKey: word.legacyKey,
            categoryKey: category?.legacyKey ?? category?.themeKey ?? "",
            english: english,
            writtenForms: forms,
            audioAssetId: word.audioAssetId,
            visual: visual
        )
    }

    private func learnerLesson(
        _ lesson: Contract.Lesson,
        packageWords: [UUID: Contract.Word],
        wordsById: [UUID: LexiconWord],
        issues: inout [ContentIssue]
    ) throws -> CurriculumLesson? {
        guard lesson.status == .published else {
            issues.append(ContentIssue(code: "unpublished_lesson", entityId: lesson.id, message: "Lesson is \(lesson.status.rawValue)"))
            return nil
        }
        for id in lesson.wordIds where packageWords[id] == nil {
            throw ContentError.unknownWord(id.uuidString)
        }
        let playable = lesson.wordIds.filter { wordsById[$0] != nil }
        if playable.count < lesson.wordIds.count {
            issues.append(ContentIssue(code: "lesson_words_skipped", entityId: lesson.id,
                                       message: "\(lesson.wordIds.count - playable.count) word(s) cannot be shown"))
        }
        guard !playable.isEmpty else {
            issues.append(ContentIssue(code: "empty_lesson", entityId: lesson.id, message: "Lesson has no playable words"))
            return nil
        }
        var steps: [Contract.ExerciseStep] = []
        for step in lesson.exerciseSequence {
            if step.type.isSupported {
                steps.append(step)
            } else {
                issues.append(ContentIssue(code: "unknown_exercise_type", entityId: lesson.id,
                                           message: "Skipped exercise type \(step.type.rawValue)"))
            }
        }
        let questions = steps.reduce(0) { $0 + max($1.questionCount, 0) }
        return CurriculumLesson(
            id: lesson.id,
            legacyKey: lesson.legacyKey,
            title: lesson.title,
            wordIds: playable,
            exerciseCount: questions > 0 ? questions : playable.count,
            entitlement: lesson.entitlement ?? "free",
            exerciseSequence: steps
        )
    }

    private func economy(from reward: Contract.RewardConfiguration?, fallback: EconomyConfig) -> EconomyConfig {
        guard let reward else { return fallback }
        var economy = fallback
        economy.xpPerCorrect = reward.xpPerCorrect
        economy.perfectLessonBonus = reward.perfectLessonBonus
        economy.reviewBonus = reward.reviewBonus ?? fallback.reviewBonus
        economy.replayXpScale = reward.replayXpScale ?? fallback.replayXpScale
        economy.starThresholds = reward.starThresholds.map { StarThreshold(minimumAccuracy: $0.minimumAccuracy, stars: $0.stars) }
        economy.dailyGoalOptions = reward.dailyGoalOptions ?? fallback.dailyGoalOptions
        economy.quickChallengeSeconds = reward.quickChallengeSeconds ?? fallback.quickChallengeSeconds
        economy.explorerWordCount = reward.explorerWordCount ?? fallback.explorerWordCount
        economy.lessonMilestone = reward.lessonMilestone ?? fallback.lessonMilestone
        return economy
    }

    private func unique<T>(_ items: [T], id: (T) -> UUID, duplicate: (UUID) -> ContentError) throws -> [UUID: T] {
        var result: [UUID: T] = [:]
        for item in items {
            if result.updateValue(item, forKey: id(item)) != nil {
                throw duplicate(id(item))
            }
        }
        return result
    }
}
