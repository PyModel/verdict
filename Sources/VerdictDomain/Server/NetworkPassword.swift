import Foundation

public enum NetworkSecretError: Error, LocalizedError, Equatable, Sendable {
    case randomBytesUnavailable(Int32)
    case unreadable(String)
    case unwritable(String)
    case missing
    case passwordNotSet
    case weakPassword

    public var errorDescription: String? {
        switch self {
        case .randomBytesUnavailable(let status): "Could not generate an API key (status \(status))"
        case .unreadable(let reason): "Could not read the network secret: \(reason)"
        case .unwritable(let reason): "Could not save the network secret: \(reason)"
        case .missing: "No API key yet. Restart the server to create one."
        case .passwordNotSet: "Set a network password, or turn off network access"
        case .weakPassword: "Use at least 8 characters from plain ASCII letters, digits and symbols, with no spaces, not starting with #"
        }
    }
}

public struct NetworkPassword: RedactedSecret, Equatable, Hashable {
    public let rawValue: String

    public init(_ raw: String) throws {
        guard raw.count >= 8, !raw.hasPrefix("#"), raw.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }) else {
            throw NetworkSecretError.weakPassword
        }
        self.rawValue = raw
    }
}
