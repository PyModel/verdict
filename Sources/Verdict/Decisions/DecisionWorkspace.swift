import SwiftUI
import VerdictApplication
import VerdictDomain

struct DecisionWorkspace: View {
    let supervisor: ServerSupervisor
    @Bindable var model: DashboardModel

    @State private var showsInspector = false

    private var mode: VerificationMode { model.mode }
    private var run: RunState { model.run(for: mode) }

    var body: some View {
        HSplitView {
            RequestColumn(
                mode: mode,
                draft: $model[draft: mode],
                serverReady: supervisor.state.isReady,
                canRun: model.canRun(mode),
                isRunning: run.isRunning,
                start: start,
                cancel: cancel
            )
            .frame(minWidth: 340, idealWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            ResultColumn(mode: mode, run: run, isStale: model.isStale(mode), inspect: showInspector)
                .frame(minWidth: 300, idealWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(mode.title)
        .navigationSubtitle(mode.summary)
        .inspector(isPresented: $showsInspector) {
            RequestInspector(
                mode: mode,
                draft: model.draft(for: mode),
                endpoint: supervisor.config.decisionsURL,
                run: run
            )
            .inspectorColumnWidth(min: 260, ideal: 320, max: 480)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Request Details", systemImage: "sidebar.trailing", action: toggleInspector)
                    .keyboardShortcut("i", modifiers: [.command, .option])
                    .help("Show the endpoint, request body and raw response (⌥⌘I)")
            }
            .standalone()
        }
    }

    private func start() {
        model.start(mode)
    }

    private func cancel() {
        model.cancel(mode)
    }

    private func showInspector() {
        showsInspector = true
    }

    private func toggleInspector() {
        showsInspector.toggle()
    }
}
