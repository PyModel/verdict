import SwiftUI
import VerdictApplication
import VerdictDomain

struct GeneralSettingsPane: View {
    @Bindable var supervisor: ServerSupervisor
    @Bindable var loginItem: LoginItem
    let showOnboarding: () -> Void

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            serverColumn
            modelColumn
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: SettingsView.width)
        .onAppear(perform: loginItem.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }

    private var serverColumn: some View {
        Form {
            Section("Server") {
                LocalServerRow(state: supervisor.state, asleep: supervisor.isAsleep, restart: supervisor.restart)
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
                Text("Press Return to apply a new port. Changing the port or network access restarts the server.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var idleChoices: [Int] {
        let choices = ServerConfig.idleSleepChoices
        return choices.contains(supervisor.idleSleepMinutes) ? choices : (choices + [supervisor.idleSleepMinutes]).sorted()
    }

    static func idleTitle(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "After 1 minute"
        case 60: "After 1 hour"
        default: "After \(minutes) minutes"
        }
    }

    private var modelColumn: some View {
        Form {
            Section("Model") {
                CurrentModelRows(supervisor: supervisor, showOnboarding: showOnboarding)
                Picker(selection: $supervisor.idleSleepMinutes) {
                    ForEach(idleChoices, id: \.self) { minutes in
                        Text(Self.idleTitle(minutes)).tag(minutes)
                    }
                } label: {
                    Text("Unload when idle")
                    Text("Frees memory; the next request loads it again.")
                }
                .help("After this long without requests, the server unloads the model to free memory. Changing this restarts the server.")
            }

            Section("Startup") {
                LoginItemRows(loginItem: loginItem)
            }

            Section("Diagnostics") {
                DiagnosticRow(title: "Configuration file", systemImage: "doc.badge.gearshape", actionTitle: "Open", action: desktop.openConfigFile)
                DiagnosticRow(title: "Server logs", systemImage: "doc.text", actionTitle: "Open", action: desktop.openServerLog)
                DiagnosticRow(title: "Diagnostic information", systemImage: "stethoscope", actionTitle: copyFeedback.isCopied ? "Copied" : "Copy", action: copyDiagnostics)
            }
        }
    }

    private func copyDiagnostics() {
        copyFeedback.copy(supervisor.diagnosticSummary(appVersion: AppBuild.versionLine), using: desktop)
    }
}
