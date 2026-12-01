import SwiftUI
import VerdictCore

struct SettingsView: View {
    @Bindable var supervisor: ServerSupervisor
    let updates: UpdateModel
    let showOnboarding: () -> Void

    var body: some View {
        Form {
            Section {
                PortPicker(supervisor: supervisor)
                Toggle("Allow Network Access", isOn: $supervisor.shareOnNetwork)
                if supervisor.shareOnNetwork {
                    Picker("Sign-in", selection: $supervisor.networkAuth) {
                        ForEach(NetworkAuth.allCases, id: \.self) { auth in
                            Text(auth.title).tag(auth)
                        }
                    }
                    switch supervisor.networkAuth {
                    case .password:
                        NetworkPasswordField(supervisor: supervisor)
                    case .none:
                        Label("Anyone on your network can use the model.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    case .apiKey:
                        LabeledContent("API key file") {
                            Text(supervisor.apiKeyURL.path(percentEncoded: false))
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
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

            UpdateSettingsSection(updates: updates)

            Section("About") {
                LabeledContent("Made by", value: "PyModel LLC")
                Button("About Verdict", action: AboutPanel.show)
            }

            Section("Diagnostics") {
                Button("Open Config File", action: ServerActions.openConfigFile)
                Button("Open Server Log", action: ServerActions.openServerLog)
                Button("Restart Server", action: supervisor.restart)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}
