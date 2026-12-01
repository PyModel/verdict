import VerdictCore

extension VerificationMode {
    var symbolName: String {
        switch self {
        case .gate: "checkmark.shield"
        case .screen: "eye"
        case .verify: "checkmark.seal"
        }
    }
}
