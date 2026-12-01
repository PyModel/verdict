import SwiftUI
import VerdictCore

struct DecisionWorkspace: View {
    let supervisor: ServerSupervisor
    @Bindable var model: DashboardModel

    @State private var serverMemory: UInt64?

    private var mode: VerificationMode { model.mode }
    private var run: RunState { model.run(for: mode) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.large) {
                Picker("Mode", selection: $model.mode) {
                    ForEach(VerificationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.large)

                RequestHeader(mode: mode, endpoint: supervisor.config.decisionsURL, run: run)

                DraftEditor(mode: mode, draft: $model[draft: mode])

                runControls

                Divider()

                DecisionResultView(run: run, isStale: model.isStale(mode))
            }
            .padding(DashboardMetrics.inset)
            .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                    .strokeBorder(.separator)
            }
            .frame(maxWidth: DashboardMetrics.contentWidth)
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RuntimeTelemetryView(
                requestTime: completed?.response.requestTime,
                inputTokens: completed?.response.inputTokens,
                sharesOnNetwork: supervisor.config.shareOnNetwork,
                isRunning: supervisor.state.isRunning,
                serverMemory: serverMemory,
                modelVariant: supervisor.config.modelVariant
            )
        }
        .task(id: TelemetryKey(completedAt: completed?.completedAt, state: supervisor.state)) {
            serverMemory = supervisor.serverMemoryBytes
        }
    }

    private var completed: CompletedRun? {
        if case .finished(let completed) = run { completed } else { nil }
    }

    private var runControls: some View {
        HStack(spacing: DashboardMetrics.medium) {
            if !supervisor.state.isReady {
                Label("The server must be ready to run a request.", systemImage: "info.circle")
            } else if !model.canRun(mode) {
                Text("Fill in every required field to run.")
            }
            Spacer()
            if run.isRunning {
                ProgressView()
                    .controlSize(.small)
                Button("Cancel") { model.cancel(mode) }
                    .keyboardShortcut(.cancelAction)
            }
            Button("Run \(mode.title)", systemImage: "play.fill") { model.start(mode) }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!supervisor.state.isReady || !model.canRun(mode) || run.isRunning)
                .help("Send this request to the local server (⌘↩)")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

private struct TelemetryKey: Equatable {
    let completedAt: Date?
    let state: ServerState
}
