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

    private func start() {
        model.start(mode)
    }

    private func cancel() {
        model.cancel(mode)
    }
}
