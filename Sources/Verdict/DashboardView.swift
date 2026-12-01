import SwiftUI
import VerdictCore

struct DashboardView: View {
    static let windowID = "dashboard"

    let supervisor: ServerSupervisor
    let model: DashboardModel
    let showOnboarding: () -> Void

    @State private var showsAgents = false

    var body: some View {
        NavigationSplitView {
            ServerControlPanel(supervisor: supervisor, showOnboarding: showOnboarding, showAgents: { showsAgents = true })
                .navigationSplitViewColumnWidth(min: 230, ideal: 280, max: 340)
        } detail: {
            DecisionWorkspace(supervisor: supervisor, model: model)
        }
        .navigationTitle("Verdict")
        .navigationSubtitle("Local decision engine")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ServerStatusLabel(state: supervisor.state, endpoint: supervisor.config.decisionsURL)
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Verdict Settings (⌘,)")
            }
        }
        .sheet(isPresented: $showsAgents) {
            AgentsSheet(supervisor: supervisor)
        }
        .frame(minWidth: 780, minHeight: 540)
    }
}
