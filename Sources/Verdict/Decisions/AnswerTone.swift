import SwiftUI
import VerdictDomain

extension DecisionTone {
    var color: Color {
        switch self {
        case .caution: .orange
        case .positive: .blue
        case .neutral: .gray
        }
    }

    var symbolName: String {
        switch self {
        case .caution: "xmark.octagon.fill"
        case .positive: "checkmark.circle.fill"
        case .neutral: "questionmark.circle.fill"
        }
    }
}
