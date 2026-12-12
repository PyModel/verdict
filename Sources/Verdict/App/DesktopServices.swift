import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VerdictDomain
import VerdictInfrastructure

protocol DesktopServices: Sendable {
    var portChoices: [ServerPort] { get }
    func portOptions(including port: ServerPort) -> [ServerPort]
    @MainActor func copyToClipboard(_ text: String)
    @MainActor func readClipboard() -> String?
    @MainActor func openConfigFile()
    @MainActor func openServerLog()
    @MainActor func revealModelFiles(at modelPath: String)
    @MainActor func openFolder(_ folder: URL) throws
    @MainActor func openRepository()
    @MainActor func chooseLocalModelURL() -> URL?
}

struct MacDesktopServices: DesktopServices {
    let paths: AppPaths
    let repositoryURL: URL
    let portChoices: [ServerPort] = [8080, 8012, 8013, 8014].compactMap(ServerPort.init(rawValue:))

    static let standard = MacDesktopServices(paths: .standard, repositoryURL: AppBuild.repositoryURL)

    func portOptions(including port: ServerPort) -> [ServerPort] {
        portChoices.contains(port) ? portChoices : portChoices + [port]
    }

    @MainActor
    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @MainActor
    func readClipboard() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    @MainActor
    func openConfigFile() {
        NSWorkspace.shared.open(paths.configURL)
    }

    @MainActor
    func openServerLog() {
        NSWorkspace.shared.open(paths.serverLogURL)
    }

    @MainActor
    func revealModelFiles(at modelPath: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: modelPath)])
    }

    @MainActor
    func openFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard NSWorkspace.shared.open(folder) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: folder.path(percentEncoded: false)])
        }
    }

    @MainActor
    func openRepository() {
        NSWorkspace.shared.open(repositoryURL)
    }

    @MainActor
    func chooseLocalModelURL() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose GGUF Model"
        panel.message = "Select a GGUF decision model file. A vision projector (mmproj) in the same folder is attached automatically."
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = paths.modelsRoot
        if let ggufType = UTType(filenameExtension: "gguf") {
            panel.allowedContentTypes = [ggufType]
        }
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}

extension EnvironmentValues {
    @Entry var desktopServices: any DesktopServices = MacDesktopServices.standard
}
