import Foundation
import Security

public enum ServerAPIKey {
    public enum KeyError: Error, LocalizedError, Equatable {
        case randomBytesUnavailable(OSStatus)
        case unreadable
        case missing
        case weakPassword

        public var errorDescription: String? {
            switch self {
            case .randomBytesUnavailable(let status): "Could not generate an API key (status \(status))"
            case .unreadable: "The API key file is empty or unreadable"
            case .missing: "No API key yet. Restart the server to create one."
            case .weakPassword: "Use at least 8 characters, no spaces, not starting with #"
            }
        }
    }

    public static func read(at url: URL) throws -> String {
        let key = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw KeyError.unreadable }
        return key
    }

    @discardableResult
    public static func ensure(at url: URL) throws -> String {
        if let key = try? read(at: url) {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
            return key
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw KeyError.randomBytesUnavailable(status) }
        let key = "vk_" + bytes.map { String(format: "%02x", $0) }.joined()
        try write(key, to: url)
        return key
    }

    public static func isAcceptablePassword(_ password: String) -> Bool {
        password.count >= 8 && !password.hasPrefix("#") && !password.contains(where: \.isWhitespace)
    }

    public static func savePassword(_ password: String, to url: URL) throws {
        guard isAcceptablePassword(password) else { throw KeyError.weakPassword }
        try write(password, to: url)
    }

    private static func write(_ secret: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(
            atPath: url.path(percentEncoded: false),
            contents: Data("\(secret)\n".utf8),
            attributes: [.posixPermissions: 0o600]
        ) else { throw KeyError.unreadable }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
    }
}
