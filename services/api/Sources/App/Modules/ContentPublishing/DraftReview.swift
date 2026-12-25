import Foundation
import SQLKit

/// Contract `ValidationReport`.
struct ValidationReport: Codable, Sendable {
    var valid: Bool
    var draftRevision: Int
    var issues: [ValidationIssue]
}

/// Everything editable, as stored.
struct DraftContent: Sendable {
    var revision: Int
    var words: [Word]
    var categories: [Category]
    var lessons: [Lesson]
    var paths: [LearningPath]
    /// Default first. Archived ones are left out.
    var rewards: [RewardConfiguration]
    var hasDefaultReward: Bool
    var features: [String: Bool]
    var entitlements: EntitlementConfiguration
    var assets: [EntityID: Asset]

    static func load(_ sql: any SQLDatabase) async throws -> DraftContent {
        struct Flag: Decodable { var key: String; var enabled: Bool }
        let flags = try await sql.documents(Flag.self, "SELECT jsonb_build_object('key', key, 'enabled', enabled)::text AS doc FROM feature_configurations")
        let assets = try await AssetRepository(sql: sql).all()
        return DraftContent(
            revision: try await sql.integer("SELECT revision AS value FROM content_draft_state WHERE id = 1"),
            words: try await sql.documents(Word.self, "SELECT (\(WordRepository.document))::text AS doc FROM words ORDER BY created_at, id"),
            categories: try await CategoryRepository(sql: sql).all(),
            lessons: try await LessonRepository(sql: sql).all(categoryID: nil, status: nil),
            paths: try await LearningPathRepository(sql: sql).all(),
            rewards: try await sql.documents(RewardConfiguration.self, """
                SELECT jsonb_build_object('id', id, 'key', key, 'xpPerCorrect', xp_per_correct, 'perfectLessonBonus', perfect_lesson_bonus, 'reviewBonus', review_bonus,
                    'replayXpScale', replay_xp_scale, 'starThresholds', star_thresholds, 'dailyGoalOptions', to_jsonb(daily_goal_options),
                    'quickChallengeSeconds', quick_challenge_seconds, 'explorerWordCount', explorer_word_count, 'lessonMilestone', lesson_milestone)::text AS doc
                FROM reward_configurations WHERE status <> 'archived' ORDER BY is_default DESC, key
                """),
            hasDefaultReward: try await sql.exists("FROM reward_configurations WHERE is_default AND status <> 'archived'"),
            features: Dictionary(uniqueKeysWithValues: flags.map { ($0.key, $0.enabled) }),
            entitlements: EntitlementConfiguration(entitlements: try await sql.documents(EntitlementConfiguration.Entry.self, """
                SELECT jsonb_build_object('key', e.key, 'products', (SELECT coalesce(jsonb_agg(jsonb_build_object('productId', p.product_id, 'displayName', p.display_name)
                    ORDER BY p.sort_order, p.product_id), '[]') FROM entitlement_products p WHERE p.entitlement_id = e.id))::text AS doc
                FROM entitlement_configurations e ORDER BY e.key
                """)),
            assets: Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })
        )
    }
}

/// Checks the whole draft and works out what learners would get (docs/API_CONTRACT.md §7).
///
/// One rule decides severity: what a learner can reach from a learning path must be complete, so a
/// problem there is an error and blocks publishing. Unfinished work elsewhere is a warning and is
/// left out, so one editor's half-written word does not stop everyone else.
struct DraftReview: Sendable {
    let draft: DraftContent
    private(set) var issues: [ValidationIssue] = []

    // The publishable content.
    private(set) var words: [Word] = []
    private(set) var categories: [Category] = []
    private(set) var lessons: [Lesson] = []
    private(set) var paths: [LearningPath] = []

    var isValid: Bool { !issues.contains { $0.severity == .error } }
    var report: ValidationReport { ValidationReport(valid: isValid, draftRevision: draft.revision, issues: issues) }

    private struct Problem { var code: String; var message: String; var field: String? }

    init(_ draft: DraftContent) {
        self.draft = draft
        let livePaths = draft.paths.filter { $0.status != .archived }
        let liveLessons = Dictionary(uniqueKeysWithValues: draft.lessons.filter { $0.status != .archived }.map { ($0.id, $0) })
        let reachableLessons = Set(livePaths.flatMap(\.units).flatMap(\.lessonIds)).intersection(liveLessons.keys)
        let reachableWords = Set(reachableLessons.flatMap { liveLessons[$0]!.wordIds })
        let liveCategories = draft.categories.filter { $0.status != .archived }
        let categoryIDs = Set(liveCategories.map(\.id))

        for category in liveCategories {
            if let id = category.illustrationAssetId, draft.assets[id]?.status != .ready {
                add(.error, .category, category.id, .init(code: "missing_image", message: "The illustration has not finished uploading", field: "illustrationAssetId"))
            }
            categories.append(category.asPublished())
        }

        for word in draft.words where word.status != .archived {
            let problems = problems(of: word)
            let reachable = reachableWords.contains(word.id)
            report(problems, .word, word.id, reachable: reachable)
            guard problems.isEmpty else { continue }
            for (index, form) in word.writtenForms.enumerated() where form.verificationStatus == .unverified {
                add(.warning, .word, word.id, .init(code: "unverified_written_form", message: "This \(form.script.rawValue) form is not verified yet; it is left out", field: "writtenForms[\(index)]"))
            }
            if word.visual == nil, word.imageAssetIds.isEmpty {
                add(.warning, .word, word.id, .init(code: "missing_image", message: "Word has no image or visual; exercises that show pictures skip it", field: "imageAssetIds"))
            }
            words.append(word.asPublished(categories: categoryIDs))
        }

        let publishable = Dictionary(uniqueKeysWithValues: words.map { ($0.id, $0) })
        let archivedWords = Set(draft.words.filter { $0.status == .archived }.map(\.id))
        let rewards = Set(draft.rewards.map(\.id))
        for lesson in draft.lessons where lesson.status != .archived {
            let reachable = reachableLessons.contains(lesson.id)
            var problems: [Problem] = []
            for (index, id) in lesson.wordIds.enumerated() {
                if archivedWords.contains(id) {
                    problems.append(.init(code: "broken_reference", message: "This word is archived. Remove it or restore it.", field: "wordIds[\(index)]"))
                } else if publishable[id] == nil, !reachable { // in a reachable lesson the word has its own error
                    problems.append(.init(code: "incomplete_word", message: "This word is not complete yet", field: "wordIds[\(index)]"))
                }
            }
            if let id = lesson.categoryId, !categoryIDs.contains(id) {
                problems.append(.init(code: "broken_reference", message: "The category is archived. Choose another one or restore it.", field: "categoryId"))
            }
            if let id = lesson.rewardConfigurationId, !rewards.contains(id) {
                problems.append(.init(code: "broken_reference", message: "The reward configuration is archived", field: "rewardConfigurationId"))
            }
            if lesson.wordIds.isEmpty { problems.append(.init(code: "empty_lesson", message: "Lesson has no words", field: "wordIds")) }
            if lesson.exerciseSequence.isEmpty { problems.append(.init(code: "empty_lesson", message: "Lesson has no exercises", field: "exerciseSequence")) }

            // An incomplete word has its own issue; count it here so it is not reported twice.
            let candidates = lesson.wordIds.compactMap { id in publishable[id] ?? draft.words.first { $0.id == id && $0.status != .archived } }
            for (index, step) in lesson.exerciseSequence.enumerated() {
                let field = "exerciseSequence[\(index)]"
                if step.type == .reviewChallenge {
                    for (position, source) in step.sourceLessonIDs.enumerated() where !reachableLessons.contains(source) {
                        problems.append(.init(code: "broken_reference", message: "This lesson is archived or not in a learning path", field: "\(field).config.sourceLessonIds[\(position)]"))
                    }
                    continue
                }
                let usable = candidates.filter { step.canUse($0) }.count
                let needed = step.type == .wordDiscovery ? 1 : 2
                if usable < needed {
                    problems.append(.init(code: "insufficient_words", message: "\(step.type.rawValue) needs at least \(needed) usable words; the lesson has \(usable)", field: field))
                } else if let wanted = step.wantedWords, wanted.count > usable {
                    add(.warning, .lesson, lesson.id, .init(code: "insufficient_words", message: "Asks for \(wanted.count) at a time; only \(usable) words can be used", field: "\(field).\(wanted.field)"))
                }
            }
            report(problems, .lesson, lesson.id, reachable: reachable)
            guard problems.isEmpty else { continue }
            if !reachable {
                add(.warning, .lesson, lesson.id, .init(code: "not_in_learning_path", message: "Learners cannot open this lesson: it is in no learning path", field: nil))
            }
            lessons.append(lesson.asPublished())
        }

        for path in livePaths {
            for (index, unit) in path.units.enumerated() {
                if !categoryIDs.contains(unit.categoryId) {
                    add(.error, .learningPath, path.id, .init(code: "broken_reference", message: "The category is archived. Choose another one or restore it.", field: "units[\(index)].categoryId"))
                }
                for (position, id) in unit.lessonIds.enumerated() where liveLessons[id] == nil {
                    add(.error, .learningPath, path.id, .init(code: "broken_reference", message: "This lesson is archived. Remove it or restore it.", field: "units[\(index)].lessonIds[\(position)]"))
                }
                if unit.lessonIds.isEmpty {
                    add(.warning, .learningPath, path.id, .init(code: "empty_unit", message: "This unit has no lessons; learners do not see it", field: "units[\(index)].lessonIds"))
                }
            }
            paths.append(path.asPublished())
        }

        // Publishing nothing would take every lesson away from every learner.
        if reachableLessons.isEmpty {
            issues.append(ValidationIssue(code: "nothing_to_publish", message: "No learning path contains a lesson"))
        }
        if !draft.hasDefaultReward {
            issues.append(ValidationIssue(code: "required", message: "There is no default reward configuration", entityType: AuditEntityType.rewardConfiguration.rawValue))
        }
        issues = issues.filter { $0.severity == .error } + issues.filter { $0.severity == .warning }
    }

    private func problems(of word: Word) -> [Problem] {
        var problems: [Problem] = []
        if !word.translations.contains(where: { $0.language.lowercased().split(separator: "-").first == "en" }) {
            problems.append(.init(code: "missing_translation", message: "Word has no English translation", field: "translations"))
        }
        if word.writtenForms.isEmpty {
            problems.append(.init(code: "missing_written_form", message: "Word has no written form", field: "writtenForms"))
        } else if !word.writtenForms.contains(where: \.isPublishable) {
            problems.append(.init(code: "unverified_written_form", message: "No written form is verified yet", field: "writtenForms"))
        }
        if let id = word.audioAssetId {
            if draft.assets[id]?.status != .ready {
                problems.append(.init(code: "missing_audio", message: "The recording has not finished uploading", field: "audioAssetId"))
            }
        } else {
            problems.append(.init(code: "missing_audio", message: "Word has no pronunciation audio", field: "audioAssetId"))
        }
        for (index, id) in word.imageAssetIds.enumerated() where draft.assets[id]?.status != .ready {
            problems.append(.init(code: "missing_image", message: "The image has not finished uploading", field: "imageAssetIds[\(index)]"))
        }
        return problems
    }

    private mutating func report(_ problems: [Problem], _ type: AuditEntityType, _ id: EntityID, reachable: Bool) {
        for var problem in problems {
            if !reachable { problem.message += " (not in a learning path; left out)" }
            add(reachable ? .error : .warning, type, id, problem)
        }
    }

    private mutating func add(_ severity: ValidationIssue.Severity, _ type: AuditEntityType, _ id: EntityID, _ problem: Problem) {
        issues.append(ValidationIssue(severity: severity, code: problem.code, message: problem.message, entityType: type.rawValue, entityId: id, field: problem.field))
    }

    /// The snapshot. The same draft, version and time always give the same bytes.
    func package(version: Int, publishedAt: Date) -> ContentPackage {
        let used = Set(words.flatMap(\.assetIDs) + categories.compactMap(\.illustrationAssetId))
        return ContentPackage(
            version: version, publishedAt: publishedAt, words: words, categories: categories, learningPaths: paths, lessons: lessons, rewardConfigurations: draft.rewards,
            assets: draft.assets.values.filter { used.contains($0.id) }.sorted { $0.id.description < $1.id.description }.map { $0.asPublished() },
            features: draft.features, entitlements: draft.entitlements
        )
    }
}

// MARK: - What learners get of each item

extension WrittenForm {
    var isPublishable: Bool { verificationStatus != .unverified }
}

extension Word {
    /// Without editors' notes, unverified spellings and archived categories.
    func asPublished(categories: Set<EntityID>) -> Word {
        var word = self
        word.status = .published
        word.notes = nil
        word.writtenForms = writtenForms.filter(\.isPublishable)
        word.categoryIds = categoryIds.filter(categories.contains)
        return word
    }
}

extension Category {
    func asPublished() -> Category { var copy = self; copy.status = .published; return copy }
}

extension Lesson {
    func asPublished() -> Lesson { var copy = self; copy.status = .published; return copy }
}

extension LearningPath {
    func asPublished() -> LearningPath { var copy = self; copy.status = .published; return copy }
}

extension Asset {
    /// Without the editor's file name. The location is in the manifest, not here.
    func asPublished() -> Asset {
        var copy = self
        copy.originalFilename = nil
        copy.deliveryUrl = nil
        return copy
    }
}

extension ExerciseStep {
    var sourceLessonIDs: [EntityID] {
        guard case .array(let values)? = config?["sourceLessonIds"] else { return [] }
        return values.compactMap { if case .string(let text) = $0 { EntityID(text) } else { nil } }
    }

    /// Whether the word has what this exercise shows. Every published word has audio and a form.
    func canUse(_ word: Word) -> Bool {
        switch type {
        case .pictureRecognition: return word.visual != nil || !word.imageAssetIds.isEmpty
        case .wordRecognition:
            guard case .string(let script)? = config?["promptScript"] else { return true }
            return word.writtenForms.contains { $0.script.rawValue == script && $0.isPublishable }
        default: return true
        }
    }

    /// How many words the exercise shows together, if set.
    var wantedWords: (count: Int, field: String)? {
        if case .integer(let pairs)? = config?["pairCount"] { return (pairs, "config.pairCount") }
        return answerChoiceCount.map { ($0, "answerChoiceCount") }
    }
}
