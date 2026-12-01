import SwiftUI
import VerdictDomain

struct AnswerBadge: View {
    let option: DecisionQuestion.Option

    var body: some View {
        Label(option.title, systemImage: AnswerTone(key: option.key).symbolName)
            .font(.callout)
            .foregroundStyle(AnswerTone(key: option.key).color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(AnswerTone(key: option.key).color.opacity(0.12), in: .rect(cornerRadius: 6))
            .accessibilityLabel("Model answer: \(option.title)")
            .help("The model's top answer. It is not a policy decision.")
    }
}
