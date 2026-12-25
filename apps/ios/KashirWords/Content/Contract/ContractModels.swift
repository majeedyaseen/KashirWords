import Foundation

/// Codable mirror of `contracts/openapi.yaml` (v0.1 DRAFT) — wire format only.
///
/// These types decode exactly what the backend publishes. They are mapped into the app's domain
/// model by `ContentPackageMapper`; views never see them. Enumerations are *open*: an unknown
/// value decodes instead of failing, so the app can skip and report it (contracts/README rule 5).
enum Contract {

    // MARK: - Open enumerations

    struct ContentStatus: RawRepresentable, Codable, Hashable, Sendable {
        var rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
        static let draft = Self(rawValue: "draft")
        static let published = Self(rawValue: "published")
        static let archived = Self(rawValue: "archived")
    }

    /// ISO 15924 script code (ADR-0004).
    struct Script: RawRepresentable, Codable, Hashable, Sendable {
        var rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
        static let arabic = Self(rawValue: "Arab")
        static let devanagari = Self(rawValue: "Deva")
        static let latin = Self(rawValue: "Latn")
    }

    struct VerificationStatus: RawRepresentable, Codable, Hashable, Sendable {
        var rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
        static let legacy = Self(rawValue: "legacy")
        static let unverified = Self(rawValue: "unverified")
        static let verified = Self(rawValue: "verified")

        /// ADR-0004: learners only see legacy or verified written forms.
        var isLearnerVisible: Bool { self == .legacy || self == .verified }
    }

    struct AssetKind: RawRepresentable, Codable, Hashable, Sendable {
        var rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
        static let audio = Self(rawValue: "audio")
        static let image = Self(rawValue: "image")
    }

    enum ExerciseType: Hashable, Sendable, Codable {
        case pictureRecognition
        case listenAndIdentify
        case wordRecognition
        case audioMatching
        case memoryMatching
        case dragDropMatching
        case wordDiscovery
        case quickChallenge
        case reviewChallenge
        /// A type this build does not know. Skipped and reported, never a crash.
        case unsupported(String)

        static let known: [ExerciseType] = [
            .pictureRecognition, .listenAndIdentify, .wordRecognition, .audioMatching, .memoryMatching,
            .dragDropMatching, .wordDiscovery, .quickChallenge, .reviewChallenge
        ]

        init(rawValue: String) {
            self = Self.known.first { $0.rawValue == rawValue } ?? .unsupported(rawValue)
        }

        var rawValue: String {
            switch self {
            case .pictureRecognition: return "pictureRecognition"
            case .listenAndIdentify: return "listenAndIdentify"
            case .wordRecognition: return "wordRecognition"
            case .audioMatching: return "audioMatching"
            case .memoryMatching: return "memoryMatching"
            case .dragDropMatching: return "dragDropMatching"
            case .wordDiscovery: return "wordDiscovery"
            case .quickChallenge: return "quickChallenge"
            case .reviewChallenge: return "reviewChallenge"
            case .unsupported(let raw): return raw
            }
        }

        var isSupported: Bool {
            if case .unsupported = self { return false }
            return true
        }

        init(from decoder: Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    // MARK: - Content

    struct WrittenForm: Codable, Hashable, Sendable {
        var script: Script
        var value: String
        var verificationStatus: VerificationStatus
    }

    struct Translation: Codable, Hashable, Sendable {
        /// BCP 47 language tag, e.g. `en`.
        var language: String
        var value: String
    }

    struct Visual: Codable, Hashable, Sendable {
        var kind: String
        var value: String
    }

    struct Word: Codable, Hashable, Sendable {
        var id: UUID
        var legacyKey: String?
        var schemaVersion: Int
        var status: ContentStatus
        var writtenForms: [WrittenForm]
        var translations: [Translation]
        var notes: String?
        var categoryIds: [UUID]
        var audioAssetId: UUID?
        var imageAssetIds: [UUID]
        var primaryImageAssetId: UUID?
        var visual: Visual?
        var revision: Int
        var updatedAt: String?
    }

    struct Category: Codable, Hashable, Sendable {
        var id: UUID
        var legacyKey: String?
        var title: String
        var description: String?
        var themeKey: String?
        var illustrationAssetId: UUID?
        var sortOrder: Int
        var status: ContentStatus
    }

    struct ExerciseStep: Codable, Hashable, Sendable {
        var type: ExerciseType
        var questionCount: Int
        var difficulty: String
        var answerChoiceCount: Int?
        var modes: [String]?
        var config: JSONValue?
    }

    struct Lesson: Codable, Hashable, Sendable {
        var id: UUID
        var legacyKey: String?
        var title: String
        var categoryId: UUID?
        var wordIds: [UUID]
        var exerciseSequence: [ExerciseStep]
        var rewardConfigurationId: UUID?
        var entitlement: String?
        var status: ContentStatus
        var revision: Int?
    }

    struct LearningPathUnit: Codable, Hashable, Sendable {
        var id: UUID
        var title: String
        var categoryId: UUID
        var locationKey: String?
        var lessonIds: [UUID]
        var sortOrder: Int
    }

    struct LearningPath: Codable, Hashable, Sendable {
        var id: UUID
        var legacyKey: String?
        var title: String
        var units: [LearningPathUnit]
    }

    struct Asset: Codable, Hashable, Sendable {
        var id: UUID
        var kind: AssetKind
        var mimeType: String
        var byteSize: Int
        var sha256: String
        var version: Int
        var replacesAssetId: UUID?
        var durationMs: Int?
        var width: Int?
        var height: Int?
        var altText: String?
        var status: String
        var deliveryUrl: String?
        var failureReasons: [String]?
    }

    struct StarThreshold: Codable, Hashable, Sendable {
        var minimumAccuracy: Double
        var stars: Int
    }

    struct RewardConfiguration: Codable, Hashable, Sendable {
        var id: UUID
        var key: String?
        var xpPerCorrect: Int
        var perfectLessonBonus: Int
        var reviewBonus: Int?
        var replayXpScale: Double?
        var starThresholds: [StarThreshold]
        var dailyGoalOptions: [Int]?
        var quickChallengeSeconds: Int?
        var explorerWordCount: Int?
        var lessonMilestone: Int?
    }

    /// The contract's `Error` response body.
    struct ErrorBody: Codable, Hashable, Sendable {
        var code: String
        var message: String
        var requestId: String?
    }

    struct ManifestAsset: Codable, Hashable, Sendable {
        var id: UUID
        var kind: AssetKind
        var byteSize: Int
        var sha256: String
        var url: String
        var lessonIds: [UUID]?
        /// Required from contract v1.0.0-rc.1; optional here so v0.1 manifests still decode.
        var mimeType: String?
    }

    struct ContentManifest: Codable, Hashable, Sendable {
        var version: Int
        var schemaVersion: Int
        var minimumClientSchemaVersion: Int
        var publishedAt: String
        var packageUrl: String
        var packageSha256: String
        /// Required from contract v1.0.0-rc.1; checked before hashing when present.
        var packageByteSize: Int?
        var assets: [ManifestAsset]
    }

    struct ContentPackage: Codable, Hashable, Sendable {
        var version: Int
        var schemaVersion: Int
        var words: [Word]
        var categories: [Category]
        var learningPaths: [LearningPath]
        var lessons: [Lesson]
        var rewardConfigurations: [RewardConfiguration]
        /// Required by the contract; optional here so v0.1 packages still decode.
        var features: [String: Bool]?
        var assets: [Asset]?
    }

    /// Highest `ContentPackage.schemaVersion` this build understands.
    static let supportedSchemaVersion = 1
}

/// Arbitrary JSON, for type-specific blobs such as `ExerciseStep.config`.
enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}
