import SwiftUI
import VerdictCore

struct MenuContent: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let updates: UpdateModel
    let showOnboarding: () -> Void

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            PanelHeader(state: supervisor.state, url: supervisor.config.decisionsURL)
            DownloadProgressItem(downloader: downloader)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)

            Divider().padding(.vertical, 6)

            PanelRow(title: "Overview…", action: openDashboard) {
                Image(systemName: "rectangle.split.2x1")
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

            NetworkAccessSection(supervisor: supervisor, copied: copied, copy: copy)

            PanelRow("Restart Server", action: supervisor.restart)
            PanelRow(title: "Copy API URL", action: copyAPIURL) { CopyIcon(isCopied: copied == "url") }

            Divider().padding(.vertical, 6)

            PanelRow(title: supervisor.needsModel ? "Download Model…" : "Model…", action: showOnboarding) {
                if let variant = supervisor.config.modelVariant {
                    Text(verbatim: variant).font(.callout.monospaced())
                }
            }
            PanelRow("Open Config File", action: ServerActions.openConfigFile)
            PanelRow("Show Model Files") { ServerActions.showModelFiles(of: supervisor) }
            PanelRow("Open Server Log", action: ServerActions.openServerLog)

            Divider().padding(.vertical, 6)

            if let release = updates.available {
                PanelRow(title: "Update Available: \(release.version)", action: openUpdate) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                }
            }
            PanelRow("About Verdict", action: AboutPanel.show)
            PanelRow("Check for Updates…", action: checkForUpdates)
            PanelRow(title: "Settings…", action: showSettings) {
                Text(verbatim: "⌘,").font(.callout)
            }
            PanelRow(title: "Quit Verdict", action: quit) {
                Text(verbatim: "⌘Q").font(.callout)
            }
            .keyboardShortcut("q")
        }
        .padding(8)
        .focusEffectDisabled()
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = nil
        }
    }

    private func openDashboard() {
        openWindow(id: DashboardView.windowID)
        NSApp.activate()
    }

    private func openUpdate() {
        guard let release = updates.available else { return }
        NSWorkspace.shared.open(release.downloadURL ?? release.pageURL)
    }

    private func checkForUpdates() {
        Task { await updates.check() }
        openSettings()
        NSApp.activate()
    }

    private func showSettings() {
        openSettings()
        NSApp.activate()
    }

    private func copyAPIURL() {
        copy(supervisor.config.decisionsURL.absoluteString, "url")
    }

    private func copy(_ text: String, _ id: String) {
        ServerActions.copy(text)
        copied = id
    }

    private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
