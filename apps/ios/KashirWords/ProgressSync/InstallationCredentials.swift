import Foundation
import Security

/// The anonymous identity of this app installation and its tokens. Random: it says nothing about
/// the learner or the device.
struct InstallationCredentials: Codable, Equatable, Sendable {
    var installationId: UUID
    var tokens: Contract.TokenPair
}

protocol CredentialStoring: Sendable {
    /// `nil` only when nothing is stored. Throws when the store cannot be read right now, so that a
    /// locked Keychain is never mistaken for a new installation.
    func load() throws -> InstallationCredentials?
    func save(_ credentials: InstallationCredentials) throws
}

/// Keeps the credentials in the Keychain: on this device only, never in a backup or iCloud.
struct KeychainCredentialStore: CredentialStoring {
    struct KeychainError: Error, Equatable { var status: OSStatus }

    var service = "com.KashmiriWords.installation"
    private let account = "credentials"

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    func load() throws -> InstallationCredentials? {
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            // Unreadable data cannot be repaired; a new registration replaces it.
            return (result as? Data).flatMap { try? JSONDecoder().decode(InstallationCredentials.self, from: $0) }
        case errSecItemNotFound: return nil
        default: throw KeychainError(status: status)
        }
    }

    func save(_ credentials: InstallationCredentials) throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(credentials),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() {
        SecItemDelete(item as CFDictionary)
    }
}
