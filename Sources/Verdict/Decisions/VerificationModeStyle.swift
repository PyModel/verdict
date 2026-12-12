import VerdictDomain

extension VerificationMode {
    var runTitle: String {
        self == .decide ? "Run Decision" : "Run \(title)"
    }

    var symbolName: String {
        switch self {
        case .decide: "slider.horizontal.3"
        case .gate: "checkmark.shield"
        case .screen: "doc.text.magnifyingglass"
        case .verify: "checkmark.seal"
        }
    }
}
