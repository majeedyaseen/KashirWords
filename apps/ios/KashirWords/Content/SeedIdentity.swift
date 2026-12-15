import CryptoKit
import Foundation

extension UUID {
    /// Name-based UUID, version 5 (SHA-1), as defined in RFC 9562 §5.5.
    static func v5(namespace: UUID, name: String) -> UUID {
        var input = withUnsafeBytes(of: namespace.uuid) { Array($0) }
        input.append(contentsOf: Array(name.utf8))
        var b = Array(Insecure.SHA1.hash(data: input).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}

/// Deterministic IDs for the 61 legacy words and their curriculum (ADR-0003).
///
/// The backend derives the same IDs when it generates `contracts/seed`, so progress recorded
/// offline against the bundled legacy content reconciles with server content without mapping.
enum SeedIdentity {
    static let namespace = UUID(uuidString: "90626f4a-f67a-45bd-aac6-bec0b6a517c2")!

    enum Kind: String, Sendable {
        /// `unit` (learning-path units) follows contract v1.0.0-rc.1, ADR-0009-contract-v1-conventions.
        case word, category, lesson, course, asset, unit
    }

    /// `uuid5(namespace, "<kind>:<legacy-id>")`; assets use the legacy audio path as the id.
    static func id(_ kind: Kind, _ legacyKey: String) -> UUID {
        .v5(namespace: namespace, name: "\(kind.rawValue):\(legacyKey)")
    }
}
