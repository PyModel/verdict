import SwiftUI
import VerdictCore

struct ResultColumn: View {
    let mode: VerificationMode
    let run: RunState
    let isStale: Bool

    @State private var showsRawResponse = false
    @State private var copied = false

    private var completed: CompletedRun? {
        if case .finished(let completed) = run { completed } else { nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                HStack {
                    Text("Result")
                        .font(.headline)
                    Spacer()
                    if completed != nil {
                        Button(copied ? "Copied" : "Copy JSON", action: copyJSON)
                            .buttonStyle(.link)
                            .font(.callout)
                    }
                }
                switch run {
                case .idle:
                    VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                        Label("Ready to \(mode.title.lowercased())", systemImage: mode.symbolName)
                            .font(.title3.bold())
                        Text("Fill in the request, then choose Run \(mode.title) or press ⌘↩. The model on this Mac answers.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, DashboardMetrics.small)
                case .running:
                    HStack(spacing: DashboardMetrics.small) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Asking the model…")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, DashboardMetrics.small)
                case .failed(let message):
                    FailedRunView(message: message)
                case .finished(let completed):
                    FinishedRunView(mode: mode, completed: completed, isStale: isStale, inspect: inspectRawResponse)
                }
            }
            .padding(DashboardMetrics.large)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.background.secondary)
        .sheet(isPresented: $showsRawResponse) {
            RawResponseSheet(json: completed?.response.rawJSON ?? "")
        }
        .task(id: copied) {
            await resetCopied()
        }
    }

    private func copyJSON() {
        guard let completed else { return }
        ServerActions.copy(completed.response.rawJSON)
        copied = true
    }

    private func inspectRawResponse() {
        showsRawResponse = true
    }

    private func resetCopied() async {
        guard copied else { return }
        try? await Task.sleep(for: .seconds(1.5))
        copied = false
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
            if let primary, let choice = primary.choice {
                ResultCard(option: choice, probability: primary.rows.first { $0.key == choice.key }?.probability ?? 0)
            }
            ForEach(completed.response.answers) { answer in
                AnswerSection(answer: answer)
            }
            ExecutionDetails(mode: mode, response: completed.response, completedAt: completed.completedAt)
            Button(action: inspect) {
                Text("Inspect Raw Response")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            Text("Model probabilities, not a policy decision. verdict-mcp turns these into auto, review or escalate.")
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
        let tone = AnswerTone(key: option.key)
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

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            if answer.question.kind == .choice {
                Text(answer.question.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(answer.rows) { row in
                ProbabilityBar(title: row.title, probability: row.probability, tint: AnswerTone(key: row.key).color)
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
            Group {
                LabeledContent("Mode", value: mode.title)
                Divider()
                LabeledContent("Engine", value: response.model ?? "Local model")
                Divider()
                LabeledContent("Request time", value: RuntimeFormat.milliseconds(response.requestTime))
                Divider()
                LabeledContent("Input tokens", value: response.inputTokens.map(String.init) ?? "Not reported")
                Divider()
                LabeledContent("Completed", value: completedAt.formatted(date: .omitted, time: .standard))
            }
            .monospacedDigit()
        }
    }
}
