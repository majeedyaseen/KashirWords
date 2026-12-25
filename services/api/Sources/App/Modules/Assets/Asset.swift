import Foundation

enum AssetKind: String, Codable, Sendable { case audio, image }
enum AssetStatus: String, Codable, Sendable { case pendingUpload, processing, ready, failed, archived }

/// What may be uploaded (docs/API_CONTRACT.md §8).
enum AssetPolicy {
    static let maximumByteSize = 5 * 1024 * 1024
    static let maximumSide = 4096
    static let uploadTTL = 15 * 60

    enum MIMEType: String, Codable, Sendable {
        case mp3 = "audio/mpeg", png = "image/png", jpeg = "image/jpeg", webp = "image/webp"

        var kind: AssetKind { self == .mp3 ? .audio : .image }
        var fileExtension: String {
            switch self {
            case .mp3: "mp3"
            case .png: "png"
            case .jpeg: "jpg"
            case .webp: "webp"
            }
        }
    }
}

/// Contract `Asset`.
struct Asset: Codable, Sendable {
    var id: EntityID
    var kind: AssetKind
    var mimeType: AssetPolicy.MIMEType
    var byteSize: Int
    var sha256: String
    var version: Int
    @ExplicitNull var replacesAssetId: EntityID?
    @ExplicitNull var originalFilename: String?
    @ExplicitNull var durationMs: Int? = nil
    @ExplicitNull var width: Int? = nil
    @ExplicitNull var height: Int? = nil
    @ExplicitNull var altText: String?
    var status: AssetStatus
    @ExplicitNull var deliveryUrl: String? = nil
    var failureReasons: [String]
    var createdAt: Date

    /// Where the verified bytes are kept. Never changes: a replacement is a new asset.
    var objectKey: String { "assets/\(id)/v\(version).\(mimeType.fileExtension)" }
    /// Where the browser puts the bytes before they are verified.
    var uploadKey: String { "uploads/\(id)" }
}

/// Contract `UploadIntentRequest`.
struct UploadIntentRequest: Codable, Sendable {
    var kind: AssetKind
    var mimeType: AssetPolicy.MIMEType
    var byteSize: Int
    var sha256: String
    var replacesAssetId: EntityID?
    var originalFilename: String?
    var altText: String?
}

/// Contract `UploadIntent`.
struct UploadIntent: Codable, Sendable {
    var asset: Asset
    var uploadUrl: String
    var uploadMethod = "PUT"
    var uploadHeaders: [String: String]
    var expiresAt: Date
}

/// Contract `AssetUpdate`. `altText` is required but may be null.
struct AssetUpdate: Decodable, Sendable {
    var altText: String?

    private enum CodingKeys: CodingKey { case altText }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard container.contains(.altText) else {
            throw DecodingError.keyNotFound(CodingKeys.altText, .init(codingPath: [], debugDescription: "missing"))
        }
        altText = try container.decodeIfPresent(String.self, forKey: .altText)
    }
}
