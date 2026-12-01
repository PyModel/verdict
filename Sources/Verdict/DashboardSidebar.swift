import SwiftUI
import VerdictCore

struct DashboardSidebar: View {
    @Bindable var model: DashboardModel

    var body: some View {
        List(selection: $model.destination) {
            Section("Workspace") {
                ForEach(VerificationMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.symbolName)
                        .tag(DashboardDestination.decision(mode))
                }
            }
            Section("Engine") {
                Label("Server", systemImage: "server.rack")
                    .tag(DashboardDestination.server)
                Label("Model", systemImage: "cpu")
                    .tag(DashboardDestination.model)
            }
            Section("Development") {
                Label("Server Log", systemImage: "doc.text")
                    .tag(DashboardDestination.serverLog)
                Label("Connect an Agent", systemImage: "point.3.connected.trianglepath.dotted")
                    .tag(DashboardDestination.agents)
            }
        }
        .listStyle(.sidebar)
    }
}
