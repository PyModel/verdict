import VerdictDomain

extension VerificationMode {
    var symbolName: String {
        switch self {
        case .gate: "checkmark.shield"
        case .screen: "doc.text.magnifyingglass"
        case .verify: "checkmark.seal"
        }
    }
}
