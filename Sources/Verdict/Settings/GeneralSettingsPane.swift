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
        HStack(alignment: .top, spacing: SettingsMetrics.pagePadding * 2) {
            serverColumn
            modelColumn
        }
        .padding(SettingsMetrics.pagePadding)
        .frame(width: SettingsView.width)
        .onAppear(perform: loginItem.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }

    private var serverColumn: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionSpacing) {
            SettingsSection("Server") {
                LocalServerRow(state: supervisor.state, asleep: supervisor.isAsleep, restart: supervisor.restart)
            }

            SettingsSection("Connection") {
                LabeledContent("Port") {
                    PortField(supervisor: supervisor)
                }
                SettingsToggleRow(
                    title: "Allow network access",
                    detail: supervisor.shareOnNetwork ? "Other devices on your network can reach the server." : "Only apps on this Mac can reach the server.",
                    isOn: $supervisor.shareOnNetwork
                )
                if supervisor.shareOnNetwork {
                    NetworkSettingsRows(supervisor: supervisor)
                }
                AddressRow(title: "Server address", url: supervisor.config.baseURL)
            } footer: {
                Text("Press Return to apply a new port. Changing the port or network access restarts the server.")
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
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionSpacing) {
            SettingsSection("Model") {
                CurrentModelRows(supervisor: supervisor, showOnboarding: showOnboarding)
                SettingsRow("Unload when idle", detail: "Frees memory; the next request loads it again.") {
                    Picker("Unload when idle", selection: $supervisor.idleSleepMinutes) {
                        ForEach(idleChoices, id: \.self) { minutes in
                            Text(Self.idleTitle(minutes)).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .help("After this long without requests, the server unloads the model to free memory. Changing this restarts the server.")
            }

            SettingsSection("Startup") {
                LoginItemRows(loginItem: loginItem)
            }

            SettingsSection("Diagnostics") {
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
