import Foundation

public enum HuggingFaceTokenPolicy {
    public static func validated(_ raw: String) -> String? {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = token.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "_") }
        guard token.hasPrefix("hf_"), (8...256).contains(token.count), allowed else { return nil }
        return token
    }
}
