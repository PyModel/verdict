import SwiftUI
import VerdictCore

struct DecisionResultView: View {
    let run: RunState
    let isStale: Bool

    var body: some View {
        switch run {
        case .idle:
            ContentUnavailableView {
                Label("No Result Yet", systemImage: "checkmark.seal")
            } description: {
                Text("Fill in the fields above and choose Run (⌘↩). Results come from the model on this Mac.")
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        case .running:
            ProgressView("Asking the model…")
                .frame(maxWidth: .infinity, minHeight: 120)
        case .failed(let message):
            Label {
                VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                    Text("The request failed, so no result is shown.")
                        .bold()
                    Text(message)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
            .padding(DashboardMetrics.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.red.opacity(0.08), in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
        case .finished(let completed):
            finished(completed)
        }
    }

    private func finished(_ completed: CompletedRun) -> some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            if isStale {
                Label("The inputs changed after this result from \(completed.completedAt.formatted(date: .omitted, time: .standard)). Run again for a current answer.", systemImage: "clock.arrow.circlepath")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            ForEach(completed.response.answers) { answer in
                VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                    if answer.question.kind == .choice {
                        Text(answer.question.title)
                            .font(.headline)
                    }
                    ForEach(answer.rows) { row in
                        ProbabilityBar(title: row.title, probability: row.probability, tint: AnswerTone(key: row.key).color)
                    }
                }
            }
            Text("Model probabilities, not a policy decision. verdict-mcp turns these into auto, review or escalate.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .opacity(isStale ? 0.6 : 1)
    }
}
