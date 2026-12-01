import SwiftUI
import VerdictCore

struct ServerPage: View {
    @Bindable var supervisor: ServerSupervisor

    @State private var copied: String?

    private var networkDetail: String {
        guard supervisor.shareOnNetwork else { return "Connections restricted to this Mac" }
        return "Other devices on your network can connect on 0.0.0.0"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Server", subtitle: "Manage your local inference service and connectivity.")
                ServerStatusCard(state: supervisor.state, restart: supervisor.restart)
                ControlCard("Connection") {
                    VStack(alignment: .leading, spacing: DashboardMetrics.small) {
                        Text("API endpoint")
                        EndpointField(url: supervisor.config.decisionsURL.absoluteString, isCopied: copied == "url", copy: copyAPIURL)
                    }
                    .padding(DashboardMetrics.large)
                    Divider()
                    ControlRow("Port", detail: "Changing it restarts the server") {
                        PortPicker(supervisor: supervisor)
                            .labelsHidden()
                            .fixedSize()
                    }
                    Divider()
                    ControlRow("Network access", detail: networkDetail) {
                        Toggle("Network access", isOn: $supervisor.shareOnNetwork)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                    if supervisor.shareOnNetwork {
                        Divider()
                        NetworkSignInRows(supervisor: supervisor, copied: copied, copy: copy)
                    }
                }
                ControlCard("Diagnostics") {
                    LinkRow(title: "Configuration file", detail: "View the server configuration", systemImage: "gearshape", action: ServerActions.openConfigFile)
                    Divider()
                    LinkRow(title: "Server logs", detail: "Inspect activity in Console", systemImage: "list.bullet", action: ServerActions.openServerLog)
                }
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Server")
        .task(id: copied) {
            await resetCopied()
        }
    }

    private func copyAPIURL() {
        copy(supervisor.config.decisionsURL.absoluteString, "url")
    }

    private func copy(_ text: String, _ id: String) {
        ServerActions.copy(text)
        copied = id
    }

    private func resetCopied() async {
        guard copied != nil else { return }
        try? await Task.sleep(for: .seconds(1.5))
        copied = nil
    }
}
