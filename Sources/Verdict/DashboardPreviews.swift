import SwiftUI
import VerdictCore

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
        DecisionResultView(run: .idle, isStale: false)
        DecisionResultView(run: .running, isStale: false)
        DecisionResultView(run: .failed(DecisionsError.timedOut.localizedDescription), isStale: false)
    }
    .padding()
    .frame(width: 620)
}

#Preview("Server status") {
    VStack(alignment: .leading, spacing: 12) {
        ForEach([ServerState.ready(images: true), .loading, .restarting(attempt: 1, of: 3), .failed("Port 8080 is in use"), .stopped], id: \.summary) { state in
            ServerStatusLabel(state: state, endpoint: URL(string: "http://127.0.0.1:8012/v1/decisions")!)
        }
    }
    .padding()
}

#Preview("Telemetry") {
    VStack(spacing: 0) {
        RuntimeTelemetryView(requestTime: .milliseconds(48), inputTokens: 316, sharesOnNetwork: false, isRunning: true, serverMemory: 11_100_000_000, modelVariant: "Q8_0")
        RuntimeTelemetryView(requestTime: nil, inputTokens: nil, sharesOnNetwork: true, isRunning: false, serverMemory: nil, modelVariant: nil)
    }
    .frame(width: 760)
}
