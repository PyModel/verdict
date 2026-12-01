import Foundation

public struct HuggingFaceToken: RedactedSecret, Equatable, Hashable {
    public let rawValue: String

    public init?(_ raw: String) {
        let token = raw.trimmed
        let allowed = token.unicodeScalars.allSatisfy {
            $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_")
        }
        guard token.hasPrefix("hf_"), (8...256).contains(token.count), allowed else { return nil }
        self.rawValue = token
    }
}

public enum HuggingFaceTokenError: LocalizedError, Equatable, Sendable {
    case storedTokenInvalid

    public var errorDescription: String? {
        "The Hugging Face token saved in the Keychain is not valid. Paste a new token."
    }
}
