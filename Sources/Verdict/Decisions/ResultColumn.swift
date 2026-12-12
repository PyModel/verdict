import SwiftUI
import VerdictDomain

struct ResultColumn: View {
    let mode: VerificationMode
    let run: RunState
    let isStale: Bool
    let inspect: () -> Void

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()

    private var completed: CompletedRun? {
        if case .finished(let completed) = run { completed } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Result")
                    .font(.headline)
                Spacer()
                if completed != nil {
                    Button(copyFeedback.isCopied ? "Copied" : "Copy JSON", action: copyJSON)
                        .buttonStyle(.link)
                }
            }
            .padding([.horizontal, .top], DashboardMetrics.inset)
            switch run {
            case .idle:
                ContentUnavailableView {
                    Label("No Result Yet", systemImage: mode.symbolName)
                } description: {
                    Text("Choose \(mode.runTitle) to ask the model on this Mac.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .running:
                ContentUnavailableView {
                    ProgressView()
                } description: {
                    Text("Asking the model…")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ScrollView {
                    FailedRunView(message: message)
                        .padding(DashboardMetrics.inset)
                }
            case .finished(let completed):
                ScrollView {
                    FinishedRunView(mode: mode, completed: completed, isStale: isStale, inspect: inspect)
                        .padding(DashboardMetrics.inset)
                }
            }
        }
        .background(.background.secondary)
    }

    private func copyJSON() {
        guard let completed else { return }
        copyFeedback.copy(completed.response.rawJSON, using: desktop)
    }
}

private struct FailedRunView: View {
    let message: String

    var body: some View {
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
    }
}

private struct FinishedRunView: View {
    let mode: VerificationMode
    let completed: CompletedRun
    let isStale: Bool
    let inspect: () -> Void

    private var primary: DecisionResponse.Answer? {
        mode.primaryQuestion.flatMap(completed.response.answer)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            if isStale {
                Label("The request changed after this result from \(completed.completedAt.formatted(date: .omitted, time: .standard)). Run again for a current answer.", systemImage: "clock.arrow.circlepath")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            if let primary, case .choice(let choice, let probability, _) = primary.outcome {
                ResultCard(option: choice, probability: probability)
            }
            ForEach(completed.response.answers) { answer in
                AnswerSection(answer: answer, showsChoice: answer.id != primary?.id)
            }
            ExecutionDetails(mode: mode, response: completed.response, completedAt: completed.completedAt)
            Button("Show Raw Response", systemImage: "sidebar.trailing", action: inspect)
            Text(mode == .decide ? "Check the probabilities before acting on a result." : "verdict-mcp uses these probabilities to suggest auto, review or escalate.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .opacity(isStale ? 0.6 : 1)
    }
}

private struct ResultCard: View {
    let option: DecisionQuestion.Option
    let probability: Double

    var body: some View {
        let tone = option.tone
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            HStack(alignment: .firstTextBaseline) {
                Label(option.title, systemImage: tone.symbolName)
                    .font(.title2.bold())
                    .foregroundStyle(tone.color)
                Spacer()
                Text(probability, format: .percent.precision(.fractionLength(0)))
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(option.criterion)
                .foregroundStyle(.secondary)
        }
        .padding(DashboardMetrics.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.color.opacity(0.1), in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                .strokeBorder(tone.color.opacity(0.35))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Model answer: \(option.title), \(probability.formatted(.percent.precision(.fractionLength(0))))")
    }
}

private struct AnswerSection: View {
    let answer: DecisionResponse.Answer
    let showsChoice: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            if answer.question.kind != .noul {
                Text(answer.question.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if case .score(let value, let distribution) = answer.outcome {
                Text("Score: \(value, format: .number.precision(.fractionLength(0...2))) of \(distribution.count - 1)")
                    .font(.headline)
            } else if showsChoice, let selected = answer.choice {
                Text(selected.title).font(.headline)
            }
            ForEach(answer.rows) { row in
                ProbabilityBar(title: row.title, probability: row.probability, tint: row.tone.color)
            }
        }
    }
}

private struct ExecutionDetails: View {
    let mode: VerificationMode
    let response: DecisionResponse
    let completedAt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            Text("Execution Details")
                .font(.headline)
            Grid(alignment: .leading, horizontalSpacing: DashboardMetrics.large, verticalSpacing: DashboardMetrics.tight) {
                DetailRow(title: "Mode", value: mode.title)
                DetailRow(title: "Engine", value: response.model ?? "Local model")
                DetailRow(title: "Request time", value: RuntimeFormat.milliseconds(response.requestTime))
                DetailRow(title: "Input tokens", value: response.inputTokens.map(String.init) ?? "Not reported")
                DetailRow(title: "Completed", value: completedAt.formatted(date: .omitted, time: .standard))
            }
            .font(.callout)
            .monospacedDigit()
        }
    }
}

private struct DetailRow: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
        }
    }
}
