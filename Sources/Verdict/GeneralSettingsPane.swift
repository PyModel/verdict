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
                Text("Connection")
            } footer: {
                Text("Changing the port or network access restarts the server.")
                    .foregroundStyle(.secondary)
            }

            Section("Model") {
                CurrentModelRows(supervisor: supervisor, showOnboarding: showOnboarding)
            }

            Section("Diagnostics") {
                DiagnosticRow(title: "Configuration file", systemImage: "doc.badge.gearshape", actionTitle: "Open", action: ServerActions.openConfigFile)
                DiagnosticRow(title: "Server logs", systemImage: "doc.text", actionTitle: "Open", action: ServerActions.openServerLog)
                DiagnosticRow(title: "Diagnostic information", systemImage: "stethoscope", actionTitle: copiedDiagnostics ? "Copied" : "Copy", action: copyDiagnostics)
            }
        }
        .formStyle(.grouped)
        .task(id: copiedDiagnostics) {
            guard copiedDiagnostics else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copiedDiagnostics = false
        }
    }

    private func copyDiagnostics() {
        ServerActions.copy(supervisor.config.diagnosticSummary(
            state: supervisor.state,
            appVersion: AppBuild.versionLine,
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            home: NSHomeDirectory()
        ))
        copiedDiagnostics = true
    }
}
