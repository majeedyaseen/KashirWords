import Crypto
import Vapor

/// Bcrypt over a SHA-256 digest of the password. Bcrypt alone ignores everything after 72 bytes,
/// while the contract allows 1024 characters; the digest keeps every character significant.
struct PasswordHasher: Sendable {
    static let minimumLength = 12
    static let maximumLength = 1024

    let cost: Int
    let threadPool: NIOThreadPool

    func hash(_ password: String) async throws -> String {
        let input = Self.prepared(password)
        return try await threadPool.runIfActive { [cost] in try Bcrypt.hash(input, cost: cost) }
    }

    func verify(_ password: String, against hash: String) async throws -> Bool {
        let input = Self.prepared(password)
        return try await threadPool.runIfActive { try Bcrypt.verify(input, created: hash) }
    }

    private static func prepared(_ password: String) -> String {
        Data(SHA256.hash(data: Data(password.precomposedStringWithCanonicalMapping.utf8))).base64EncodedString()
    }

    /// Password policy: length only (no composition rules), as the contract states.
    static func validate(_ password: String, field: String, _ validator: inout Validator) {
        let length = password.unicodeScalars.count
        if length < minimumLength {
            validator.fail(field, "too_short", "Must be at least \(minimumLength) characters")
        } else if length > maximumLength {
            validator.fail(field, "too_long", "Must be at most \(maximumLength) characters")
        }
    }
}

extension Application {
    var passwordHasher: PasswordHasher { PasswordHasher(cost: appConfig.bcryptCost, threadPool: threadPool) }

    private struct DecoyHashKey: StorageKey { typealias Value = String }

    /// A hash no password matches. Verifying against it makes a login for an unknown email take as
    /// long as one for a known email, so response times do not reveal which accounts exist.
    var decoyPasswordHash: String {
        storage[DecoyHashKey.self] ?? ""
    }

    func prepareDecoyPasswordHash() async throws {
        storage[DecoyHashKey.self] = try await passwordHasher.hash(OpaqueToken.generate())
    }
}

/// Random 256-bit tokens; only their SHA-256 is stored.
enum OpaqueToken {
    static func generate() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func hash(_ token: String) -> String { SHA256.hash(data: Data(token.utf8)).hexString }
}
