import SwiftUI
import VerdictApplication
import VerdictDomain

struct MenuContent: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let updater: SoftwareUpdater
    let reporter: IssueReporter
    let showOnboarding: () -> Void

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()
    @State private var panel = MenuPanel()
    @AppStorage(SettingsTab.storageKey) private var settingsTab = SettingsTab.general

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            PanelHeader(state: supervisor.state, url: supervisor.config.decisionsURL)
            DownloadProgressItem(downloader: downloader)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
            if let version = updater.pendingUpdate {
                PanelRow(title: "Update to Verdict \(version)…", action: updater.checkForUpdates) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }

            Divider().padding(.vertical, 6)

            PanelRow(title: "Overview…", action: openDashboard) {
                Image(systemName: "chart.bar.xaxis")
                    .accessibilityHidden(true)
            }

            HStack {
                Text("Port")
                Spacer()
                PortPicker(supervisor: supervisor)
                    .labelsHidden()
                    .fixedSize()
                    .focusable(false)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)

            NetworkAccessSection(supervisor: supervisor, copied: copyFeedback.activeID, copy: copy)

            PanelRow("Restart Server", closesPanel: false, action: supervisor.restart)
            PanelRow(title: "Copy API URL", closesPanel: false, action: copyAPIURL) { CopyIcon(isCopied: copyFeedback.isCopied("url")) }

            Divider().padding(.vertical, 6)

            PanelRow(title: supervisor.needsModel ? "Download Model…" : "Model…", action: showOnboarding) {
                if let variant = supervisor.config.modelVariant {
                    Text(verbatim: variant).font(.callout.monospaced())
                }
            }
            PanelRow("Open Config File", action: desktop.openConfigFile)
            PanelRow("Show Model Files") { desktop.revealModelFiles(at: supervisor.config.modelPath) }
            PanelRow("Open Server Log", action: desktop.openServerLog)

            Divider().padding(.vertical, 6)

            PanelRow("About Verdict", action: showAbout)
            PanelRow("Report an Issue…", action: reportIssue)
            if updater.isAvailable {
                PanelRow("Check for Updates…", action: updater.checkForUpdates)
            }
            PanelRow(title: "Settings…", action: showSettings) {
                Text(verbatim: "⌘,").font(.callout)
            }
            PanelRow(title: "Quit Verdict", action: quit) {
                Text(verbatim: "⌘Q").font(.callout)
            }
            .keyboardShortcut("q")
        }
        .padding(8)
        .background(PanelDismissal(panel: panel))
        .environment(\.menuPanel, panel)
        .focusEffectDisabled()
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func openDashboard() {
        openWindow(id: DashboardView.windowID)
        WindowRaiser.raise(windowID: DashboardView.windowID)
    }

    private func showAbout() {
        settingsTab = .about
        openSettings()
        WindowRaiser.raiseSettings()
    }

    private func reportIssue() {
        openWindow.reportBug(with: reporter)
        WindowRaiser.raise(windowID: ReportIssueView.windowID)
    }

    private func showSettings() {
        openSettings()
        WindowRaiser.raiseSettings()
    }

    private func copyAPIURL() {
        copy(supervisor.config.decisionsURL.absoluteString, "url")
    }

    private func copy(_ text: String, _ id: String) {
        copyFeedback.copy(text, id: id, using: desktop)
    }

    private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
