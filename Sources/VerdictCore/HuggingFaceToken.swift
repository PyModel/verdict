import Foundation
import Security

/// The optional Hugging Face access token, kept in the login keychain. Signed-in downloads get higher rate limits.
/// The token is never logged or written to the config file.
public enum HuggingFaceToken {
    public static let service = "com.pymodel.verdict"
    static let account = "huggingface-token"

    public struct KeychainError: LocalizedError, Equatable {
        public let status: OSStatus

        public var errorDescription: String? {
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "status \(status)"
            return "Keychain error: \(message)"
        }
    }

    /// The trimmed token when it has the shape of a Hugging Face token, otherwise nil.
    public static func validated(_ raw: String) -> String? {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = token.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_") }
        guard token.hasPrefix("hf_"), (8...256).contains(token.count), allowed else { return nil }
        return token
    }

    /// Whether a token is saved, without reading the secret.
    public static func exists(service: String = service) throws -> Bool {
        switch SecItemCopyMatching(query(service) as CFDictionary, nil) {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        case let status: throw KeychainError(status: status)
        }
    }

    /// The saved token, or nil when there is none. A locked or denied keychain throws instead of reading as "no token".
    public static func load(service: String = service) throws -> String? {
        var request = query(service)
        request[kSecReturnData] = true
        request[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        guard status != errSecItemNotFound else { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainError(status: status) }
        return String(data: data, encoding: .utf8)
    }

    /// Replaces the saved token in place, so a failed write never loses the previous one.
    public static func save(_ token: String, service: String = service) throws {
        let secret: [CFString: Any] = [kSecValueData: Data(token.utf8)]
        var status = SecItemUpdate(query(service) as CFDictionary, secret as CFDictionary)
        if status == errSecItemNotFound {
            let item = query(service).merging(secret) { $1 }.merging([kSecAttrLabel: "Verdict Hugging Face token"]) { $1 }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public static func delete(service: String = service) throws {
        let status = SecItemDelete(query(service) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }

    private static func query(_ service: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }
}
