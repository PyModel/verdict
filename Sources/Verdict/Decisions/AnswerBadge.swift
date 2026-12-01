import SwiftUI
import VerdictDomain

struct AnswerBadge: View {
    let option: DecisionQuestion.Option

    var body: some View {
        Label(option.title, systemImage: option.tone.symbolName)
            .font(.callout)
            .foregroundStyle(option.tone.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(option.tone.color.opacity(0.12), in: .rect(cornerRadius: 6))
            .accessibilityLabel("Model answer: \(option.title)")
            .help("The model's top answer. It is not a policy decision.")
    }
}
