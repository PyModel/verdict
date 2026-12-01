import AppKit
import SwiftUI
import Testing
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure
@testable import Verdict

@MainActor
struct ConnectionPageRenderTests {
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

    private func render(_ view: some View, size: NSSize, named name: String) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        return bitmap
    }

    @Test func theConnectionPageRendersWithNetworkAccessOffAndOn() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-connection-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let supervisor = makeSupervisor(in: folder)
        let size = NSSize(width: 900, height: 620)

        let local = try render(ConnectionPage(supervisor: supervisor), size: size, named: "connection-local")
        #expect(local.size == size)

        supervisor.shareOnNetwork = true
        supervisor.networkAuth = .apiKey
        let shared = try render(ConnectionPage(supervisor: supervisor), size: size, named: "connection-network")
        #expect(shared.size == size)
    }
}
