import SwiftUI
import VerdictCore

struct DashboardView: View {
    static let windowID = "dashboard"

    let supervisor: ServerSupervisor
    let model: DashboardModel
    let showOnboarding: () -> Void

    @FocusState private var contentFocused: Bool

    var body: some View {
        NavigationSplitView {
            DashboardSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 230)
        } detail: {
            VStack(spacing: 0) {
                switch model.destination {
                case .decision:
                    DecisionWorkspace(supervisor: supervisor, model: model)
                case .server:
                    ServerPage(supervisor: supervisor)
                case .model:
                    ModelPage(supervisor: supervisor, showOnboarding: showOnboarding)
                case .serverLog:
                    ServerLogPage()
                case .usage:
                    UsagePage()
                case .agents:
                    AgentsPage(supervisor: supervisor)
                }
                StatusBar(supervisor: supervisor, lastRun: model.run(for: model.mode))
            }
            .focusable()
            .focusEffectDisabled()
            .focused($contentFocused)
            .defaultFocus($contentFocused, true)
        }
        .navigationTitle("Verdict")
        .toolbar {
            if model.destination != .server {
                ToolbarItem(placement: .primaryAction) {
                    ServerStatusButton(supervisor: supervisor)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Verdict Settings (⌘,)")
            }
        }
        .frame(minWidth: 800, minHeight: 620)
    }
}
