import SwiftUI

struct ProbabilityBar: View {
    let title: String
    let probability: Double
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(probability, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            Capsule()
                .fill(.quaternary)
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(tint)
                            .frame(width: probability > 0 ? max(8, proxy.size.width * probability) : 0)
                    }
                }
                .clipShape(.capsule)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: probability)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text(probability, format: .percent.precision(.fractionLength(0))))
    }
}
