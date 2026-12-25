import Foundation

/// Contract `RewardConfiguration`.
struct RewardConfiguration: Codable, Sendable {
    struct StarThreshold: Codable, Sendable {
        var minimumAccuracy: Double
        var stars: Int
    }
    var id: EntityID
    @ExplicitNull var key: String?
    var xpPerCorrect: Int
    var perfectLessonBonus: Int
    var reviewBonus: Int
    var replayXpScale: Double
    var starThresholds: [StarThreshold]
    var dailyGoalOptions: [Int]
    @ExplicitNull var quickChallengeSeconds: Int?
    @ExplicitNull var explorerWordCount: Int?
    @ExplicitNull var lessonMilestone: Int?
}

/// Contract `EntitlementConfiguration`.
struct EntitlementConfiguration: Codable, Sendable {
    struct Product: Codable, Sendable {
        var productId: String
        var displayName: String
    }
    struct Entry: Codable, Sendable {
        var key: Entitlement
        var products: [Product]
    }
    var entitlements: [Entry]
}

/// Contract `ContentPackage`.
struct ContentPackage: Codable, Sendable {
    var version: Int
    var schemaVersion = 1
    var publishedAt: Date
    var words: [Word]
    var categories: [Category]
    var learningPaths: [LearningPath]
    var lessons: [Lesson]
    var rewardConfigurations: [RewardConfiguration]
    var assets: [Asset]
    var features: [String: Bool]
    var entitlements: EntitlementConfiguration
}

/// Contract `ContentManifest`.
struct ContentManifest: Codable, Sendable {
    struct Item: Codable, Sendable {
        var id: EntityID
        var kind: AssetKind
        var mimeType: AssetPolicy.MIMEType
        var byteSize: Int
        var sha256: String
        var url: String
        var lessonIds: [EntityID]
    }
    var version: Int
    var schemaVersion = 1
    var minimumClientSchemaVersion = 1
    var publishedAt: Date
    var packageUrl: String
    var packageSha256: String
    var packageByteSize: Int
    var assets: [Item]

    /// Each asset lists the lessons that need it, in learning order, so clients can preload.
    static func assets(of package: ContentPackage, storage: AssetStorage) -> [Item] {
        var lessons: [EntityID: [EntityID]] = [:]
        let words = Dictionary(uniqueKeysWithValues: package.words.map { ($0.id, $0) })
        for lesson in package.lessons {
            for id in Set(lesson.wordIds.compactMap { words[$0] }.flatMap(\.assetIDs)) { lessons[id, default: []].append(lesson.id) }
        }
        return package.assets.map {
            Item(id: $0.id, kind: $0.kind, mimeType: $0.mimeType, byteSize: $0.byteSize, sha256: $0.sha256, url: storage.publicURL($0.objectKey), lessonIds: lessons[$0.id] ?? [])
        }
    }
}

extension Word {
    var assetIDs: [EntityID] { [audioAssetId].compactMap(\.self) + imageAssetIds }
}
