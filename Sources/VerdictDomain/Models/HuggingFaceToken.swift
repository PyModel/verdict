import Foundation

public struct HuggingFaceToken: Equatable, Hashable, CustomStringConvertible, CustomDebugStringConvertible, Sendable {
    public let rawValue: String

    public init?(_ raw: String) {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = token.unicodeScalars.allSatisfy {
            $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_")
        }
        guard token.hasPrefix("hf_"), (8...256).contains(token.count), allowed else { return nil }
        self.rawValue = token
    }

    public var description: String { "<redacted>" }
    public var debugDescription: String { "<redacted>" }
}
