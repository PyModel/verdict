import SwiftUI
import VerdictCore

struct MenuContent: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let showOnboarding: () -> Void

    private static let portChoices = [8080, 8012, 8013, 8014]

    var body: some View {
        Text(supervisor.state.summary)
        Text(supervisor.config.decisionsURL.absoluteString)
        if case .downloading(let received, let total) = downloader.phase, total > 0 {
            Text("Downloading model: \(received * 100 / total)%")
        }

        Divider()

        Picker("Port", selection: $supervisor.port) {
            ForEach(portOptions, id: \.self) { port in
                Text(String(port)).tag(port)
            }
        }
        Button("Restart Server", action: supervisor.restart)
        Button("Copy API URL", action: copyAPIURL)

        Divider()

        Button(supervisor.needsModel ? "Download Model…" : "Model…", action: showOnboarding)
        Button("Open Config File") {
            NSWorkspace.shared.open(ServerConfig.fileURL)
        }
        Button("Show Model Files") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: supervisor.config.modelPath)])
        }
        Button("Open Server Log") {
            NSWorkspace.shared.open(ServerSupervisor.logURL)
        }

        Divider()

        Button("Quit Verdict") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    /// The presets, plus a custom port set in the config file.
    private var portOptions: [Int] {
        Self.portChoices.contains(supervisor.port) ? Self.portChoices : Self.portChoices + [supervisor.port]
    }

    private func copyAPIURL() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(supervisor.config.decisionsURL.absoluteString, forType: .string)
    }
}
