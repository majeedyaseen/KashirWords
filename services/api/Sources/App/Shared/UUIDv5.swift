import Crypto
import Foundation

/// Name-based UUIDv5 (RFC 9562, SHA-1), used for deterministic seed IDs (ADR-0003, ADR-0009).
enum UUIDv5 {
    /// ADR-0003 namespace for Kashir Words seed content.
    static let seedNamespace = UUID(uuidString: "90626f4a-f67a-45bd-aac6-bec0b6a517c2")!

    /// Seed ID kinds: ADR-0003 (`word`, `category`, `lesson`, `course`, `asset`) plus ADR-0009
    /// (`unit`, `rewardConfiguration`).
    enum Kind: String, Sendable, CaseIterable {
        case word, category, lesson, course, asset, unit, rewardConfiguration
    }

    /// `uuid5(seedNamespace, "<kind>:<legacyKey>")`.
    static func seedID(_ kind: Kind, _ legacyKey: String) -> UUID {
        make(namespace: seedNamespace, name: "\(kind.rawValue):\(legacyKey)")
    }

    static func make(namespace: UUID, name: String) -> UUID {
        var data = withUnsafeBytes(of: namespace.uuid) { Data($0) }
        data.append(contentsOf: Array(name.utf8))
        var bytes = Array(Insecure.SHA1.hash(data: data).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 9562 variant
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
