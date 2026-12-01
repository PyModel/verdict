import AppKit
import VerdictCore

@MainActor
enum ServerActions {
    static let portChoices = [8080, 8012, 8013, 8014]

    static func portOptions(including port: Int) -> [Int] {
        portChoices.contains(port) ? portChoices : portChoices + [port]
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func openConfigFile() {
        NSWorkspace.shared.open(ServerConfig.fileURL)
    }

    static func showModelFiles(of supervisor: ServerSupervisor) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: supervisor.config.modelPath)])
    }

    static func openServerLog() {
        NSWorkspace.shared.open(ServerSupervisor.logURL)
    }
}
