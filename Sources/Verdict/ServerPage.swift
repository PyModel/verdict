import SwiftUI
import VerdictCore

struct ServerPage: View {
    @Bindable var supervisor: ServerSupervisor

    @State private var copied = false

    var body: some View {
        Form {
            Section("Service") {
                LabeledContent("State") {
                    Label(supervisor.state.summary, systemImage: supervisor.state.symbolName)
                        .foregroundStyle(supervisor.state.indicatorColor)
                }
                LabeledContent("Endpoint") {
                    Text(supervisor.config.decisionsURL.absoluteString)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                }
                PortPicker(supervisor: supervisor)
                LabeledContent("Network access", value: supervisor.config.shareOnNetwork ? "On (\(supervisor.config.networkAuth.title))" : "Off, 127.0.0.1 only")
            }
            Section("Operations") {
                Button("Restart Server", systemImage: "arrow.clockwise", action: supervisor.restart)
                Button(copied ? "Copied" : "Copy API URL", systemImage: copied ? "checkmark" : "doc.on.doc", action: copyAPIURL)
                SettingsLink {
                    Label("Network and Sign-in Settings…", systemImage: "gearshape")
                }
            }
            Section("Diagnostics") {
                if case .failed(let reason) = supervisor.state {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                Button("Open Config File", systemImage: "doc.badge.gearshape", action: ServerActions.openConfigFile)
                Button("Open Server Log in Console", systemImage: "doc.text", action: ServerActions.openServerLog)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Server")
        .task(id: copied) {
            await resetCopied()
        }
    }

    private func copyAPIURL() {
        ServerActions.copy(supervisor.config.decisionsURL.absoluteString)
        copied = true
    }

    private func resetCopied() async {
        guard copied else { return }
        try? await Task.sleep(for: .seconds(1.5))
        copied = false
    }
}
