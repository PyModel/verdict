import Foundation

public enum NetworkSecretError: Error, LocalizedError, Equatable, Sendable {
    case randomBytesUnavailable(Int32)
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

public struct NetworkPassword: Equatable, Hashable, CustomStringConvertible, CustomDebugStringConvertible, Sendable {
    public let rawValue: String

    public init(_ raw: String) throws {
        guard NetworkSecretPolicy.isAcceptablePassword(raw) else {
            throw NetworkSecretError.weakPassword
        }
        self.rawValue = raw
    }

    public var description: String { "<redacted>" }
    public var debugDescription: String { "<redacted>" }
}

public enum NetworkSecretPolicy {
    public static func isAcceptablePassword(_ password: String) -> Bool {
        password.count >= 8 && !password.hasPrefix("#") && !password.contains(where: \.isWhitespace)
    }
}
