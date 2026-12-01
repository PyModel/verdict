import SwiftUI
import VerdictApplication
import VerdictDomain

struct ServerPage: View {
    @Bindable var supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Server", subtitle: "Manage your local inference service.")
                ServerStatusCard(state: supervisor.state, configError: supervisor.configError ?? supervisor.configNotice ?? supervisor.loadingNotice, restart: supervisor.restart)
                ControlCard("Diagnostics") {
                    LinkRow(title: "Configuration file", detail: "View the server configuration", systemImage: "gearshape", action: desktop.openConfigFile)
                    Divider()
                    LinkRow(title: "Server logs", detail: "Inspect activity in Console", systemImage: "list.bullet", action: desktop.openServerLog)
                }
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Server")
    }
}
