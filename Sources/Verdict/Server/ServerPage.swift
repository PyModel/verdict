import SwiftUI
import VerdictApplication
import VerdictDomain

struct ServerPage: View {
    @Bindable var supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()

    private var networkDetail: String {
        guard supervisor.shareOnNetwork else { return "Connections restricted to this Mac" }
        return "Other devices on your network can connect on 0.0.0.0"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Server", subtitle: "Manage your local inference service and connectivity.")
                ServerStatusCard(state: supervisor.state, configError: supervisor.configError ?? supervisor.configNotice ?? supervisor.loadingNotice, restart: supervisor.restart)
                ControlCard("Connection") {
                    VStack(alignment: .leading, spacing: DashboardMetrics.small) {
                        Text("API endpoint")
                        EndpointField(
                            url: supervisor.config.decisionsURL.absoluteString,
                            isCopied: copyFeedback.isCopied("url"),
                            copy: copyAPIURL
                        )
                    }
                    .padding(DashboardMetrics.large)
                    Divider()
                    ControlRow("Port", detail: "Press Return to apply; the server restarts") {
                        PortField(supervisor: supervisor)
                    }
                    Divider()
                    ControlRow("Network access", detail: networkDetail) {
                        Toggle("Network access", isOn: $supervisor.shareOnNetwork)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                    if supervisor.shareOnNetwork {
                        Divider()
                        NetworkSignInRows(supervisor: supervisor, copied: copyFeedback.activeID, copy: copy)
                    }
                }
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

    private func copyAPIURL() {
        copy(supervisor.config.decisionsURL.absoluteString, "url")
    }

    private func copy(_ text: String, _ id: String) {
        copyFeedback.copy(text, id: id, using: desktop)
    }
}
