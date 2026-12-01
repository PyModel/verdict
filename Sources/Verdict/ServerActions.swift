import AppKit
import UniformTypeIdentifiers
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

    static func chooseLocalModel(for supervisor: ServerSupervisor) {
        let panel = NSOpenPanel()
        panel.title = "Choose GGUF Model"
        panel.message = "Select a Decider GGUF model file. A vision projector (mmproj) in the same folder is attached automatically."
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = ModelRelease.modelsRoot
        if let ggufType = UTType(filenameExtension: "gguf") {
            panel.allowedContentTypes = [ggufType]
        }
        guard panel.runModal() == .OK, let modelURL = panel.url else { return }
        let projectorURL = ModelRelease.siblingProjector(nextTo: modelURL)
        supervisor.useLocalModel(
            modelPath: modelURL.path(percentEncoded: false),
            mmprojPath: projectorURL?.path(percentEncoded: false),
            alias: ModelRelease.inferredAlias(from: modelURL)
        )
    }

    static func openServerLog() {
        NSWorkspace.shared.open(ServerSupervisor.logURL)
    }
}
