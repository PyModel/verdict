import Foundation
import Security
import VerdictDomain

public struct FileNetworkSecretStore: NetworkSecretStore {
    public let apiKeyURL: URL
    public let passwordURL: URL

    public init(apiKeyURL: URL = AppPaths.standard.apiKeyURL, passwordURL: URL = AppPaths.standard.passwordURL) {
        self.apiKeyURL = apiKeyURL
        self.passwordURL = passwordURL
    }

    public init(directory: URL) {
        self.apiKeyURL = directory.appending(path: "api-key")
        self.passwordURL = directory.appending(path: "network-password")
    }

    public func secretLocation(for auth: NetworkAuth) -> URL? {
        switch auth {
        case .none: nil
        case .apiKey: apiKeyURL
        case .password: passwordURL
        }
    }

    public func readAPIKey() throws -> String {
        do {
            return try Self.readFile(at: apiKeyURL)
        } catch {
            throw NetworkSecretError.missing
        }
    }

    @discardableResult
    public func ensureAPIKey() throws -> String {
        if let key = try? Self.readFile(at: apiKeyURL) {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: apiKeyURL.path(percentEncoded: false))
            return key
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw NetworkSecretError.randomBytesUnavailable(status) }
        let key = "vk_" + bytes.map { String(format: "%02x", $0) }.joined()
        try Self.writeFile(key, to: apiKeyURL)
        return key
    }

    public func hasPassword() -> Bool {
        (try? Self.readFile(at: passwordURL)) != nil
    }

    public func readPassword() throws -> String {
        try Self.readFile(at: passwordURL)
    }

    public func savePassword(_ password: String) throws {
        guard NetworkSecretPolicy.isAcceptablePassword(password) else { throw NetworkSecretError.weakPassword }
        try Self.writeFile(password, to: passwordURL)
    }

    public static func readFile(at url: URL) throws -> String {
        let key = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw NetworkSecretError.unreadable }
        return key
    }

    private static func writeFile(_ secret: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(
            atPath: url.path(percentEncoded: false),
            contents: Data("\(secret)\n".utf8),
            attributes: [.posixPermissions: 0o600]
        ) else { throw NetworkSecretError.unreadable }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
    }
}
