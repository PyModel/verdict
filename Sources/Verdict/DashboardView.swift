import SwiftUI
import VerdictCore

struct DashboardView: View {
    static let windowID = "dashboard"

    let supervisor: ServerSupervisor
    let model: DashboardModel
    let showOnboarding: () -> Void

    var body: some View {
        NavigationSplitView {
            DashboardSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 170, ideal: 205, max: 260)
        } detail: {
            Group {
                switch model.destination {
                case .decision:
                    DecisionWorkspace(supervisor: supervisor, model: model)
                case .server:
                    ServerPage(supervisor: supervisor)
                case .model:
                    ModelPage(supervisor: supervisor, showOnboarding: showOnboarding)
                case .serverLog:
                    ServerLogPage()
                case .agents:
                    AgentsPage(supervisor: supervisor)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StatusBar(supervisor: supervisor, lastRun: model.run(for: model.mode))
            }
        }
        .navigationTitle("Verdict")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ServerStatusButton(supervisor: supervisor)
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Verdict Settings (⌘,)")
            }
        }
        .frame(minWidth: 800, minHeight: 560)
    }
}
