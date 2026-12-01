import SwiftUI
import VerdictDomain

#Preview("Probability bars") {
    VStack(spacing: 12) {
        ProbabilityBar(title: "Contradicted", probability: 0.94, tint: .orange)
        ProbabilityBar(title: "Unsupported", probability: 0.04, tint: .gray)
        ProbabilityBar(title: "Supports", probability: 0, tint: .blue)
    }
    .padding()
    .frame(width: 520)
}

#Preview("Result states") {
    VStack(spacing: 20) {
        ResultColumn(mode: .verify, run: .idle, isStale: false, inspect: {})
        ResultColumn(mode: .verify, run: .running, isStale: false, inspect: {})
        ResultColumn(mode: .verify, run: .failed(DecisionsError.timedOut.localizedDescription), isStale: false, inspect: {})
    }
    .frame(width: 520, height: 900)
}
