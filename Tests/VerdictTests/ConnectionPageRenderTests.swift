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

extension ConnectionPageRenderTests {
    private struct OfflineGateway: DecisionsGateway {
        func send(_ request: DecisionRequest) async throws -> DecisionResponse {
            Issue.record("Opening a selection should never send it.")
            throw CancellationError()
        }
    }

    @Test func decideAcceptsSharedTextAndRendersAtBothWidths() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let supervisor = makeSupervisor(in: folder)
        let quick = QuickDecision(gateway: OfflineGateway())
        try quick.receive("Battery stopped charging.")
        #expect(throws: DecisionDocumentImporter.Failure.noText) { try quick.receive("  ") }
        #expect(throws: DecisionDocumentImporter.Failure.tooLarge) { try quick.receive(String(repeating: "a", count: 1_048_576)) }
        #expect(quick.model[draft: .decide].content == "Battery stopped charging.")
        for width in [500, 900] {
            let size = NSSize(width: width, height: 640)
            let view = DecisionWorkspace(supervisor: supervisor, model: quick.model, quick: quick)
                .background(Color(nsColor: .windowBackgroundColor))
            let bitmap = try render(view.environment(\.colorScheme, width == 500 ? .dark : .light),
                                    size: size, named: "decide-\(width)")
            #expect(bitmap.size == size)
        }
    }
}
