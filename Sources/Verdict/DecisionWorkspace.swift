import SwiftUI
import VerdictCore

struct DecisionWorkspace: View {
    let supervisor: ServerSupervisor
    @Bindable var model: DashboardModel

    private var mode: VerificationMode { model.mode }
    private var run: RunState { model.run(for: mode) }

    var body: some View {
        VStack(spacing: 0) {
            WorkspaceHeader(
                mode: mode,
                endpoint: supervisor.config.decisionsURL,
                serverReady: supervisor.state.isReady,
                canRun: model.canRun(mode),
                isRunning: run.isRunning,
                start: start,
                cancel: cancel
            )
            Divider()
            HSplitView {
                RequestColumn(mode: mode, draft: $model[draft: mode])
                    .frame(minWidth: 320, idealWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
                ResultColumn(mode: mode, run: run, isStale: model.isStale(mode))
                    .frame(minWidth: 280, idealWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(mode.title)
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
