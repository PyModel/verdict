import Foundation
import Security
import VerdictDomain

public struct FileNetworkSecretStore: NetworkSecretStore {
    public let apiKeyURL: URL
    public let passwordURL: URL

    public init(apiKeyURL: URL, passwordURL: URL) {
        self.apiKeyURL = apiKeyURL
        self.passwordURL = passwordURL
    }

    public func prepareLaunchSecret(_ kind: NetworkSecretKind) throws -> URL {
        switch kind {
        case .apiKey:
            if try Self.read(apiKeyURL) == nil {
                try Self.write(Self.generateAPIKey(), to: apiKeyURL)
            }
            try Self.restrictPermissions(of: apiKeyURL)
            return apiKeyURL
        case .password:
            guard try Self.read(passwordURL) != nil else { throw NetworkSecretError.passwordNotSet }
            try Self.restrictPermissions(of: passwordURL)
            return passwordURL
        }
    }

    public func readSecret(_ kind: NetworkSecretKind) throws -> NetworkSecret {
        switch kind {
        case .apiKey:
            guard let key = try Self.read(apiKeyURL) else { throw NetworkSecretError.missing }
            return key
        case .password:
            guard let password = try Self.read(passwordURL) else { throw NetworkSecretError.passwordNotSet }
            return password
        }
    }

    public func hasPassword() -> Bool {
        FileManager.default.fileExists(atPath: passwordURL.path(percentEncoded: false))
    }

    public func savePassword(_ password: NetworkPassword) throws {
        try Self.write(password.rawValue, to: passwordURL)
    }

    static func read(_ url: URL) throws -> NetworkSecret? {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw NetworkSecretError.unreadable(error.localizedDescription)
        }
        return NetworkSecret(text)
    }

    private static func generateAPIKey() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw NetworkSecretError.randomBytesUnavailable(status) }
        return "vk_" + HexEncoding.encode(bytes)
    }

    private static func write(_ secret: String, to url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        } catch {
            throw NetworkSecretError.unwritable(error.localizedDescription)
        }
        guard FileManager.default.createFile(
            atPath: url.path(percentEncoded: false),
            contents: Data("\(secret)\n".utf8),
            attributes: [.posixPermissions: 0o600]
        ) else { throw NetworkSecretError.unwritable(url.lastPathComponent) }
        try restrictPermissions(of: url)
    }

    private static func restrictPermissions(of url: URL) throws {
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
        } catch {
            throw NetworkSecretError.unwritable(error.localizedDescription)
        }
    }
}
