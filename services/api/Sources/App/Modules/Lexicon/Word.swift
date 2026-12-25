import Foundation

enum Script: String, Codable, Sendable { case Arab, Deva, Latn }

enum VerificationStatus: String, Codable, Sendable { case legacy, unverified, verified }

struct WrittenForm: Codable, Equatable, Sendable {
    var script: Script
    var value: String
    var verificationStatus: VerificationStatus
}

struct Translation: Codable, Equatable, Sendable {
    var language: String
    var value: String
}

struct WordVisual: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case emoji, numeral, color }
    var kind: Kind
    var value: String
}

/// Contract `Word`.
struct Word: Codable, Sendable, Revisioned {
    var id: EntityID
    @ExplicitNull var legacyKey: String?
    var schemaVersion: Int
    var status: ContentStatus
    var writtenForms: [WrittenForm]
    var translations: [Translation]
    @ExplicitNull var notes: String?
    var categoryIds: [EntityID]
    @ExplicitNull var audioAssetId: EntityID?
    var imageAssetIds: [EntityID]
    @ExplicitNull var primaryImageAssetId: EntityID?
    @ExplicitNull var visual: WordVisual?
    var revision: Int
    var updatedAt: Date
}

/// Contract `WordInput`.
struct WordInput: Codable, Sendable {
    var writtenForms: [WrittenForm]
    var translations: [Translation]
    var notes: String?
    var categoryIds: [EntityID]
    var audioAssetId: EntityID?
    var imageAssetIds: [EntityID]?
    var primaryImageAssetId: EntityID?
    var visual: WordVisual?
    var status: EditableStatus?
}

/// Contract `DuplicateCheckResult`.
struct DuplicateCheckResult: Codable, Sendable {
    struct Match: Codable, Sendable {
        var wordId: EntityID
        var script: Script
        var value: String
        var status: ContentStatus
    }
    var duplicates: [Match]
}
