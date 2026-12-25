import Foundation

enum LearnerMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case picture
    case reader

    var id: String { rawValue }

    var title: String {
        switch self {
        case .picture: return "Pictures"
        case .reader: return "Words"
        }
    }

    var detail: String {
        switch self {
        case .picture: return "Hear the word and tap the picture."
        case .reader: return "Match English and Kashmiri words."
        }
    }
}

enum VisualKind: String, Codable, Hashable, Sendable {
    case emoji
    case color
    case numeral
    case symbol
}

struct WordVisual: Codable, Equatable, Hashable, Sendable {
    var kind: VisualKind
    var value: String
}

/// A word as the learner experiences it. Built from a content package (or the bundled legacy
/// seed) by the Content layer. Every word has a translation and a learner-visible written form;
/// picture and recording may be missing, and exercises that need them then leave the word out.
struct LexiconWord: Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    /// Legacy slug such as `vegetables.brinjal` (ADR-0003). Metadata only, never an identity.
    var legacyKey: String?
    /// Category key used to pick illustration styling (legacy category slug or theme key).
    var categoryKey: String
    var english: String
    var writtenForms: [Contract.WrittenForm]
    var audioAssetId: UUID?
    var visual: WordVisual?

    init(
        id: UUID,
        legacyKey: String? = nil,
        categoryKey: String,
        english: String,
        writtenForms: [Contract.WrittenForm],
        audioAssetId: UUID?,
        visual: WordVisual?
    ) {
        self.id = id
        self.legacyKey = legacyKey
        self.categoryKey = categoryKey
        self.english = english
        self.writtenForms = writtenForms
        self.audioAssetId = audioAssetId
        self.visual = visual
    }

    /// The learner-visible written form in `script`, if the word has one (ADR-0004).
    func writtenForm(_ script: Contract.Script) -> String? {
        writtenForms.first { $0.script == script && $0.verificationStatus.isLearnerVisible }?.value
    }

    /// Romanised Kashmiri shown in lessons today (legacy `Latn` forms).
    var kashmiriRoman: String { writtenForm(.latin) ?? "" }

    /// Key for the hand-drawn illustrations of legacy words; empty for newer words.
    var illustrationKey: String { legacyKey ?? "" }
}

struct CurriculumLesson: Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var legacyKey: String?
    var title: String
    var wordIds: [UUID]
    var exerciseCount: Int
    var entitlement: String
    /// Server-provided exercise configuration (supported types only). Empty for legacy lessons,
    /// which use `ExerciseEngine.defaultSteps` for the learner mode.
    var exerciseSequence: [Contract.ExerciseStep]

    init(
        id: UUID,
        legacyKey: String? = nil,
        title: String,
        wordIds: [UUID],
        exerciseCount: Int,
        entitlement: String = "free",
        exerciseSequence: [Contract.ExerciseStep] = []
    ) {
        self.id = id
        self.legacyKey = legacyKey
        self.title = title
        self.wordIds = wordIds
        self.exerciseCount = exerciseCount
        self.entitlement = entitlement
        self.exerciseSequence = exerciseSequence
    }

    /// Stable seed input for exercise shuffling. Uses the legacy key when present so sessions
    /// are identical to the ones learners saw before content moved to UUIDs.
    var seedKey: String { legacyKey ?? id.uuidString }
}

struct CurriculumUnit: Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var legacyKey: String?
    var categoryId: UUID
    var title: String
    var symbolName: String
    /// Which illustrated region the map draws for this unit (e.g. `vegetables`).
    var sceneKey: String
    var lessons: [CurriculumLesson]

    init(
        id: UUID,
        legacyKey: String? = nil,
        categoryId: UUID? = nil,
        title: String,
        symbolName: String,
        sceneKey: String = "",
        lessons: [CurriculumLesson]
    ) {
        self.id = id
        self.legacyKey = legacyKey
        self.categoryId = categoryId ?? id
        self.title = title
        self.symbolName = symbolName
        self.sceneKey = sceneKey
        self.lessons = lessons
    }
}

struct CurriculumCourse: Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var legacyKey: String?
    var title: String
    var units: [CurriculumUnit]

    init(id: UUID, legacyKey: String? = nil, title: String, units: [CurriculumUnit]) {
        self.id = id
        self.legacyKey = legacyKey
        self.title = title
        self.units = units
    }
}

/// A file the app can play or show, keyed by asset ID (never by URL).
struct ContentAsset: Equatable, Hashable, Sendable {
    var id: UUID
    var kind: Contract.AssetKind
    var byteSize: Int?
    var sha256: String?
    /// Path inside the app bundle for bundled seed assets (legacy MP3s).
    var bundlePath: String?
}

/// Something in the content that this build skipped instead of failing (reported, not fatal).
struct ContentIssue: Equatable, Hashable, Sendable {
    var code: String
    var entityId: UUID?
    var message: String
}

struct FeatureFlags: Codable, Equatable, Sendable {
    var learnerModePicker: Bool
    var streaks: Bool
    var badges: Bool
    var dailyGoal: Bool
    var parentalGate: Bool
    var subscriptions: Bool
    var hearts: Bool

    init(
        learnerModePicker: Bool = true,
        streaks: Bool = false,
        badges: Bool = false,
        dailyGoal: Bool = false,
        parentalGate: Bool = false,
        subscriptions: Bool = false,
        hearts: Bool = false
    ) {
        self.learnerModePicker = learnerModePicker
        self.streaks = streaks
        self.badges = badges
        self.dailyGoal = dailyGoal
        self.parentalGate = parentalGate
        self.subscriptions = subscriptions
        self.hearts = hearts
    }

    /// Flags from a published package. The contract treats unknown and missing flags as off.
    init(published flags: [String: Bool]) {
        func on(_ key: CodingKeys) -> Bool { flags[key.rawValue] ?? false }
        self.init(
            learnerModePicker: on(.learnerModePicker), streaks: on(.streaks), badges: on(.badges), dailyGoal: on(.dailyGoal),
            parentalGate: on(.parentalGate), subscriptions: on(.subscriptions), hearts: on(.hearts)
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        learnerModePicker = try container.decodeIfPresent(Bool.self, forKey: .learnerModePicker) ?? true
        streaks = try container.decodeIfPresent(Bool.self, forKey: .streaks) ?? false
        badges = try container.decodeIfPresent(Bool.self, forKey: .badges) ?? false
        dailyGoal = try container.decodeIfPresent(Bool.self, forKey: .dailyGoal) ?? false
        parentalGate = try container.decodeIfPresent(Bool.self, forKey: .parentalGate) ?? false
        subscriptions = try container.decodeIfPresent(Bool.self, forKey: .subscriptions) ?? false
        hearts = try container.decodeIfPresent(Bool.self, forKey: .hearts) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(learnerModePicker, forKey: .learnerModePicker)
        try container.encode(streaks, forKey: .streaks)
        try container.encode(badges, forKey: .badges)
        try container.encode(dailyGoal, forKey: .dailyGoal)
        try container.encode(parentalGate, forKey: .parentalGate)
        try container.encode(subscriptions, forKey: .subscriptions)
        try container.encode(hearts, forKey: .hearts)
    }

    private enum CodingKeys: String, CodingKey {
        case learnerModePicker
        case streaks
        case badges
        case dailyGoal
        case parentalGate
        case subscriptions
        case hearts
    }
}

struct StarThreshold: Codable, Equatable, Hashable, Sendable {
    var minimumAccuracy: Double
    var stars: Int
}

struct EconomyConfig: Equatable, Sendable {
    var xpPerCorrect: Int
    var starThresholds: [StarThreshold]
    var dailyGoalOptions: [Int]
    var perfectLessonBonus: Int
    var reviewBonus: Int
    var replayXpScale: Double
    var quickChallengeSeconds: Int
    var explorerWordCount: Int
    var lessonMilestone: Int

    init(
        xpPerCorrect: Int,
        starThresholds: [StarThreshold],
        dailyGoalOptions: [Int],
        perfectLessonBonus: Int = 0,
        reviewBonus: Int = 0,
        replayXpScale: Double = 1,
        quickChallengeSeconds: Int = 12,
        explorerWordCount: Int = 15,
        lessonMilestone: Int = 5
    ) {
        self.xpPerCorrect = xpPerCorrect
        self.starThresholds = starThresholds
        self.dailyGoalOptions = dailyGoalOptions
        self.perfectLessonBonus = perfectLessonBonus
        self.reviewBonus = reviewBonus
        self.replayXpScale = replayXpScale
        self.quickChallengeSeconds = quickChallengeSeconds
        self.explorerWordCount = explorerWordCount
        self.lessonMilestone = lessonMilestone
    }

    func stars(forAccuracy accuracy: Double) -> Int {
        let clamped = min(max(accuracy, 0), 1)
        let ranked = starThresholds.sorted { lhs, rhs in
            if lhs.minimumAccuracy == rhs.minimumAccuracy {
                return lhs.stars < rhs.stars
            }
            return lhs.minimumAccuracy < rhs.minimumAccuracy
        }
        var awarded = 0
        for threshold in ranked where clamped + 0.000_001 >= threshold.minimumAccuracy {
            awarded = max(awarded, threshold.stars)
        }
        return awarded
    }
}

extension EconomyConfig: Codable {
    private enum CodingKeys: String, CodingKey {
        case xpPerCorrect
        case starThresholds
        case dailyGoalOptions
        case perfectLessonBonus
        case reviewBonus
        case replayXpScale
        case quickChallengeSeconds
        case explorerWordCount
        case lessonMilestone
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        xpPerCorrect = try container.decode(Int.self, forKey: .xpPerCorrect)
        starThresholds = try container.decode([StarThreshold].self, forKey: .starThresholds)
        dailyGoalOptions = try container.decode([Int].self, forKey: .dailyGoalOptions)
        perfectLessonBonus = try container.decodeIfPresent(Int.self, forKey: .perfectLessonBonus) ?? 0
        reviewBonus = try container.decodeIfPresent(Int.self, forKey: .reviewBonus) ?? 0
        replayXpScale = try container.decodeIfPresent(Double.self, forKey: .replayXpScale) ?? 1
        quickChallengeSeconds = try container.decodeIfPresent(Int.self, forKey: .quickChallengeSeconds) ?? 12
        explorerWordCount = try container.decodeIfPresent(Int.self, forKey: .explorerWordCount) ?? 15
        lessonMilestone = try container.decodeIfPresent(Int.self, forKey: .lessonMilestone) ?? 5
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(xpPerCorrect, forKey: .xpPerCorrect)
        try container.encode(starThresholds, forKey: .starThresholds)
        try container.encode(dailyGoalOptions, forKey: .dailyGoalOptions)
        try container.encode(perfectLessonBonus, forKey: .perfectLessonBonus)
        try container.encode(reviewBonus, forKey: .reviewBonus)
        try container.encode(replayXpScale, forKey: .replayXpScale)
        try container.encode(quickChallengeSeconds, forKey: .quickChallengeSeconds)
        try container.encode(explorerWordCount, forKey: .explorerWordCount)
        try container.encode(lessonMilestone, forKey: .lessonMilestone)
    }
}

struct EntitlementProduct: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    var entitlement: String
    var displayName: String
}

struct EntitlementsConfig: Codable, Equatable, Sendable {
    var products: [EntitlementProduct]
}

/// Where the running content came from.
enum ContentOrigin: Equatable, Sendable {
    /// Shipped inside the app (seed package or legacy JSON).
    case bundled
    /// A downloaded package, activated after verification.
    case downloaded(version: Int)
}

struct LearningContent: Equatable, Sendable {
    /// Published content version; `0` for the bundled legacy content.
    var contentVersion: Int
    var origin: ContentOrigin = .bundled
    var words: [LexiconWord]
    var wordsById: [UUID: LexiconWord]
    var courses: [CurriculumCourse]
    var assets: [UUID: ContentAsset]
    var features: FeatureFlags
    /// The default reward configuration.
    var economy: EconomyConfig
    /// Reward configurations of lessons that name their own.
    var lessonEconomies: [UUID: EconomyConfig]
    var entitlements: EntitlementsConfig
    var issues: [ContentIssue]

    init(
        contentVersion: Int = 0,
        words: [LexiconWord],
        wordsById: [UUID: LexiconWord]? = nil,
        courses: [CurriculumCourse],
        assets: [UUID: ContentAsset] = [:],
        features: FeatureFlags,
        economy: EconomyConfig,
        lessonEconomies: [UUID: EconomyConfig] = [:],
        entitlements: EntitlementsConfig,
        issues: [ContentIssue] = []
    ) {
        self.contentVersion = contentVersion
        self.words = words
        self.wordsById = wordsById ?? Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.courses = courses
        self.assets = assets
        self.features = features
        self.economy = economy
        self.lessonEconomies = lessonEconomies
        self.entitlements = entitlements
        self.issues = issues
    }

    func economy(for lessonId: UUID) -> EconomyConfig { lessonEconomies[lessonId] ?? economy }

    var allLessons: [CurriculumLesson] {
        courses.flatMap(\.units).flatMap(\.lessons)
    }

    func words(in unit: CurriculumUnit) -> [LexiconWord] {
        var seen = Set<UUID>()
        var result: [LexiconWord] = []
        for id in unit.lessons.flatMap(\.wordIds) {
            guard seen.insert(id).inserted, let word = wordsById[id] else { continue }
            result.append(word)
        }
        return result
    }
}

enum ContentError: Error, Equatable, LocalizedError {
    case missingFile(String)
    case invalidJSON(String, String)
    case duplicateWord(String)
    case unknownWord(String)
    case invalidWord(String)
    case duplicateLesson(String)
    case invalidLesson(String)
    case invalidEntitlement(String)
    case emptyCurriculum
    case unknownLesson(String)
    case duplicateEntity(String)
    case unsupportedSchemaVersion(Int)

    var errorDescription: String? {
        switch self {
        case .missingFile(let name):
            return "The lesson file \(name) is missing."
        case .invalidJSON(let name, let detail):
            return "The lesson file \(name) could not be read. \(detail)"
        case .duplicateWord(let id):
            return "The word \(id) is listed more than once."
        case .unknownWord(let id):
            return "A lesson points at an unknown word, \(id)."
        case .invalidWord(let id):
            return "The word \(id) is incomplete."
        case .duplicateLesson(let id):
            return "The lesson \(id) is listed more than once."
        case .invalidLesson(let id):
            return "The lesson \(id) has no words to practice."
        case .invalidEntitlement(let id):
            return "The unit \(id) has an unknown access level."
        case .emptyCurriculum:
            return "There are no lessons to play."
        case .duplicateEntity(let id):
            return "The content lists \(id) more than once."
        case .unknownLesson(let id):
            return "The learning path points at an unknown lesson, \(id)."
        case .unsupportedSchemaVersion(let version):
            return "This content needs a newer version of the app (schema \(version))."
        }
    }
}
