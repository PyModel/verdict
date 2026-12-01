import SwiftUI

struct AnswerTone {
    let key: String

    var color: Color {
        switch key {
        case "contradicts", "injection": .orange
        case "supports", "safe_to_apply", "substance", "relevance": .blue
        default: .gray
        }
    }

    var symbolName: String {
        switch key {
        case "contradicts": "xmark.octagon.fill"
        case "supports": "checkmark.circle.fill"
        default: "questionmark.circle.fill"
        }
    }
}
