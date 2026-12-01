import SwiftUI
import VerdictCore

struct RequestHeader: View {
    let mode: VerificationMode
    let endpoint: URL
    let run: RunState

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.small) {
                Text(verbatim: "POST \(endpoint.path())")
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                Text(mode.toolName)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
                Spacer()
                if case .finished(let completed) = run, let key = mode.primaryQuestion,
                   let choice = completed.response.answer(key)?.choice {
                    AnswerBadge(option: choice)
                }
            }
            .foregroundStyle(.secondary)
            Text(mode.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
