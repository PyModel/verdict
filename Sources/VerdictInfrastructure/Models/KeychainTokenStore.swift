import Foundation
import Security
import VerdictDomain

public struct KeychainTokenStore: TokenStore {
    public static let defaultService = "com.pymodel.verdict"
    public static let defaultAccount = "huggingface-token"

    public struct KeychainError: LocalizedError, Equatable, Sendable {
        public let status: OSStatus

        public init(status: OSStatus) {
            self.status = status
        }

        public var errorDescription: String? {
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "status \(status)"
            return "Keychain error: \(message)"
        }
    }

    public let service: String
    public let account: String

    public init(service: String = defaultService, account: String = defaultAccount) {
        self.service = service
        self.account = account
    }

    public func exists() throws -> Bool {
        switch SecItemCopyMatching(query() as CFDictionary, nil) {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        case let status: throw KeychainError(status: status)
        }
    }

    public func load() throws -> HuggingFaceToken? {
        var request = query()
        request[kSecReturnData] = true
        request[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        guard status != errSecItemNotFound else { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        guard let data = item as? Data,
              let raw = String(data: data, encoding: .utf8),
              let token = HuggingFaceToken(raw)
        else { throw HuggingFaceTokenError.storedTokenInvalid }
        return token
    }

    public func save(_ token: HuggingFaceToken) throws {
        let secret: [CFString: Any] = [kSecValueData: Data(token.rawValue.utf8)]
        var status = SecItemUpdate(query() as CFDictionary, secret as CFDictionary)
        if status == errSecItemNotFound {
            let item = query().merging(secret) { $1 }.merging([kSecAttrLabel: "Verdict Hugging Face token"]) { $1 }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func delete() throws {
        let status = SecItemDelete(query() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }

    private func query() -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }
}
