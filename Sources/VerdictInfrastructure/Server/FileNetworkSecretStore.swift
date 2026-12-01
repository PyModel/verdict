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
        (try? Self.read(passwordURL)) != nil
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
        let staging = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).\(UUID().uuidString)")
        let descriptor = open(staging.path(percentEncoded: false), O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else {
            throw NetworkSecretError.unwritable(String(cString: strerror(errno)))
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: Data("\(secret)\n".utf8))
            try handle.close()
            guard rename(staging.path(percentEncoded: false), url.path(percentEncoded: false)) == 0 else {
                throw NetworkSecretError.unwritable(String(cString: strerror(errno)))
            }
        } catch {
            unlink(staging.path(percentEncoded: false))
            throw error as? NetworkSecretError ?? NetworkSecretError.unwritable(error.localizedDescription)
        }
    }

    private static func restrictPermissions(of url: URL) throws {
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
        } catch {
            throw NetworkSecretError.unwritable(error.localizedDescription)
        }
    }
}
