import AppKit
import SwiftUI
import Testing
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure
@testable import Verdict

@MainActor
struct SettingsLayoutRenderTests {
    static let maxAspect: CGFloat = 0.6

    private func makeSupervisor(in folder: URL) -> ServerSupervisor {
        let models = folder.appending(path: "models")
        let system = MacSystemInfo()
        return ServerSupervisor(
            configStore: FileServerConfigStore(
                fileURL: folder.appending(path: "config.json"),
                defaultConfig: .defaultConfig(modelsRoot: models, physicalMemory: system.physicalMemoryBytes)
            ),
            secretStore: FileNetworkSecretStore(apiKeyURL: folder.appending(path: "api-key"), passwordURL: folder.appending(path: "password")),
            runtime: LlamaServerRuntime(executableURL: nil, pidFileURL: folder.appending(path: "server.pid"), logURL: folder.appending(path: "server.log")),
            modelStorage: FileModelStorage(root: models, verificationDirectory: folder.appending(path: "verified")),
            system: system
        )
    }

    private func layOut(_ view: some View, named name: String, width: CGFloat = SettingsView.width) throws -> NSSize {
        let host = NSHostingView(rootView: view.frame(width: width).fixedSize(horizontal: false, vertical: true))
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        return size
    }

    @Test func theGeneralPaneIsClearlyLandscape() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-settings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let supervisor = makeSupervisor(in: folder)

        let local = try layOut(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {}), named: "settings-general")
        #expect(local.width == SettingsView.width)
        #expect(local.height <= local.width * Self.maxAspect, "General settings are \(local.width) × \(local.height)")

        supervisor.shareOnNetwork = true
        let shared = try layOut(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {}), named: "settings-general-network")
        #expect(shared.height <= shared.width * Self.maxAspect, "General settings with network access are \(shared.width) × \(shared.height)")
    }

    @Test func theSupportNoteFitsItsWindow() throws {
        let size = try layOut(SupportView(open: { _ in }, repositoryURL: AppBuild.repositoryURL, close: {}, optOut: {}), named: "support-note", width: 440)
        #expect(size.width == 440)
        #expect(size.height < 440, "The support note is \(size.width) × \(size.height)")
    }
}
