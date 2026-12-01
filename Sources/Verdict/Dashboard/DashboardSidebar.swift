import SwiftUI
import VerdictApplication
import VerdictDomain

struct DashboardSidebar: View {
    @Bindable var model: DashboardModel

    var body: some View {
        List(selection: $model.destination) {
            SidebarItem(title: "Overview", systemImage: "chart.bar.xaxis")
                .tag(DashboardDestination.usage)
            Section("Workspace") {
                ForEach(VerificationMode.allCases) { mode in
                    SidebarItem(title: mode.title, systemImage: mode.symbolName)
                        .tag(DashboardDestination.decision(mode))
                }
            }
            Section("Engine") {
                SidebarItem(title: "Server", systemImage: "server.rack")
                    .tag(DashboardDestination.server)
                SidebarItem(title: "Model", systemImage: "cpu")
                    .tag(DashboardDestination.model)
            }
            Section("Development") {
                SidebarItem(title: "Connection", systemImage: "network")
                    .tag(DashboardDestination.connection)
                SidebarItem(title: "Server Log", systemImage: "doc.text")
                    .tag(DashboardDestination.serverLog)
                SidebarItem(title: "Connect an Agent", systemImage: "point.3.connected.trianglepath.dotted")
                    .tag(DashboardDestination.agents)
            }
        }
        .listStyle(.sidebar)
    }
}
