import SwiftUI
import VerdictCore

struct GeneralSettingsPane: View {
    @Bindable var supervisor: ServerSupervisor
    let showOnboarding: () -> Void

    @State private var copiedDiagnostics = false

    var body: some View {
        Form {
            Section {
                LocalServerRow(state: supervisor.state, restart: supervisor.restart)
            }

            Section {
                LabeledContent("Port") {
                    PortField(supervisor: supervisor)
                }
                Toggle(isOn: $supervisor.shareOnNetwork) {
                    Text("Allow network access")
                    Text(supervisor.shareOnNetwork ? "Other devices on your network can reach the server." : "Only apps on this Mac can reach the server.")
                }
                if supervisor.shareOnNetwork {
                    NetworkSettingsRows(supervisor: supervisor)
                }
                AddressRow(title: "Server address", url: supervisor.config.baseURL)
            } header: {
                Text("Server")
            } footer: {
                Text("Changing the port or network access restarts the server.")
                    .foregroundStyle(.secondary)
            }

            Section("Model") {
                LabeledContent("Quantization", value: supervisor.config.modelVariant ?? "—")
                LabeledContent("Status", value: supervisor.state.summary)
                Button(supervisor.needsModel ? "Download Model…" : "Change Model…", action: showOnboarding)
            }

            Section("Diagnostics") {
                Button("Open Config File", action: ServerActions.openConfigFile)
                Button("Open Server Log", action: ServerActions.openServerLog)
                Button("Restart Server", action: supervisor.restart)
            }
        }
        .formStyle(.grouped)
    }
}
