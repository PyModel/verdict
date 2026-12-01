import SwiftUI
import VerdictCore

struct MenuContent: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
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
            PanelRow("Open Config File", action: openConfigFile)
            PanelRow("Show Model Files", action: showModelFiles)
            PanelRow("Open Server Log", action: openServerLog)

            Divider().padding(.vertical, 6)

            PanelRow(title: "Quit Verdict", action: quit) {
                Text(verbatim: "⌘Q").font(.callout)
            }
            .keyboardShortcut("q")
        }
        .padding(8)
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = nil
        }
    }

    private var portOptions: [Int] {
        Self.portChoices.contains(supervisor.port) ? Self.portChoices : Self.portChoices + [supervisor.port]
    }

    private func copyAPIURL() {
        copy(supervisor.config.decisionsURL.absoluteString, "url")
    }

    private func copy(_ text: String, _ id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = id
    }

    private func openConfigFile() {
        NSWorkspace.shared.open(ServerConfig.fileURL)
    }

    private func showModelFiles() {
        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: supervisor.config.modelPath)])
    }

    private func openServerLog() {
        NSWorkspace.shared.open(ServerSupervisor.logURL)
    }

    private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
