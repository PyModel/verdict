import AppKit
import SwiftUI
import Testing
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure
@testable import Verdict

@MainActor
struct ModelPickerRenderTests {
    private struct NoTokenStore: TokenStore {
        func exists() throws -> Bool { false }
        func load() throws -> HuggingFaceToken? { nil }
        func save(_ token: HuggingFaceToken) throws {}
        func delete() throws {}
    }

    private func makePicker(in folder: URL, present: [ModelRelease]) throws -> ModelOnboardingModel {
        let models = folder.appending(path: "models")
        let system = MacSystemInfo()
        let storage = FileModelStorage(root: models, verificationDirectory: folder.appending(path: "verified"))
        for release in present {
            for file in release.files {
                let url = release.location(of: file, in: models)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil)
                let handle = try FileHandle(forWritingTo: url)
                try handle.truncate(atOffset: UInt64(file.size))
                try handle.close()
            }
        }
        let supervisor = ServerSupervisor(
            configStore: FileServerConfigStore(
                fileURL: folder.appending(path: "config.json"),
                defaultConfig: .defaultConfig(modelsRoot: models, physicalMemory: system.physicalMemoryBytes)
            ),
            secretStore: FileNetworkSecretStore(apiKeyURL: folder.appending(path: "api-key"), passwordURL: folder.appending(path: "password")),
            runtime: LlamaServerRuntime(executableURL: nil, pidFileURL: folder.appending(path: "server.pid"), logURL: folder.appending(path: "server.log")),
            modelStorage: storage,
            system: system
        )
        let downloader = ModelDownloader(storage: storage, transfer: HuggingFaceArtifactTransfer())
        let picker = ModelOnboardingModel(supervisor: supervisor, downloader: downloader, tokenStore: NoTokenStore(), system: system)
        picker.prepare(selecting: nil)
        return picker
    }

    private func render(_ view: some View, width: CGFloat, named name: String) throws -> CGImage {
        let renderer = ImageRenderer(content: view.frame(width: width).background(Color(nsColor: .windowBackgroundColor)))
        renderer.scale = 2
        let image = try #require(renderer.cgImage, "\(name) did not render")
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        return image
    }

    @Test func thePickerRendersFreshAndWithAModelOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-render-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        let fresh = try makePicker(in: folder.appending(path: "fresh"), present: [])
        try renderScrollable(ModelPickerSheet(model: fresh), named: "picker-sheet")
        _ = try render(ModelPickerSections(model: fresh, chooseFile: {}).padding(), width: 600, named: "picker-fresh")

        let onDisk = try makePicker(in: folder.appending(path: "on-disk"), present: [.deciderFlash])
        #expect(onDisk.releases(in: [.inUse]) == [.deciderFlash])
        _ = try render(ModelPickerSections(model: onDisk, chooseFile: {}).padding(), width: 600, named: "picker-flash-in-use")
        #expect(onDisk.selectedServerState == .stopped)
        try renderScrollable(ModelPickerSheet(model: onDisk), named: "picker-configured-stopped")
        onDisk.select(.decider27BQ4)
        _ = try render(ModelPickerSections(model: onDisk, chooseFile: {}).padding(), width: 600, named: "picker-27b-selected")
        onDisk.select(.clef2Q4)
        let lowDisk = ModelAdvice(
            capacities: [ModelCapacity(release: .clef2Q4, requiredDiskBytes: 35_000_000_000, availableDiskBytes: 15_000_000_000)],
            pressure: .elevated,
            suggestion: .deciderFlash
        )
        let preview = ModelPickerSections(model: onDisk, chooseFile: {}).environment(\.modelAdvice, lowDisk)
        _ = try render(preview.padding(), width: 600, named: "picker-clef2-selected")
        try renderScrollable(ModelPickerSheet(model: onDisk), named: "picker-clef2-download")
        onDisk.select(.clef2Q8)
        try renderScrollable(ModelPickerSheet(model: onDisk).preferredColorScheme(.light), named: "picker-clef2-local")
        let step = OnboardingModelStep(model: onDisk, back: {}, next: {})
            .frame(width: 568, height: 360)
            .padding()
            .background(Color(nsColor: .windowBackgroundColor))
        try renderScrollable(step, named: "onboarding-model-step")
    }

    @Test func openingAModelFolderUnderARegularFileReportsAnError() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(throws: (any Error).self) {
            try MacDesktopServices.standard.openFolder(file.appending(path: "models"))
        }
    }

    private func renderScrollable(_ view: some View, named name: String) throws {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.layoutIfNeeded()
        window.displayIfNeeded()
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scroll = try #require(scrollView(in: host))
        let document = try #require(scroll.documentView)
        #expect(scroll.contentSize.height > 0)
        #expect(document.frame.height > scroll.contentSize.height)
        #expect(document.frame.width <= scroll.contentSize.width + 1)
        if let directory = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: URL(filePath: directory).appending(path: "\(name).png"))
        }
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for child in view.subviews {
            if let scroll = scrollView(in: child) { return scroll }
        }
        return nil
    }

    @Test func theFilesCardAlignsBothRows() throws {
        _ = try render(
            ModelFilesCard(
                modelPath: "/Users/someone/Library/Application Support/Verdict/models/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf",
                projectorPath: "/Users/someone/Library/Application Support/Verdict/models/pplx-decider-flash-v1.3-GGUF/mmproj-pplx-decider-flash-v1.3-BF16.gguf"
            ).padding(),
            width: 720,
            named: "files-card"
        )
        _ = try render(ModelFilesCard(modelPath: "/m/model.gguf", projectorPath: nil).padding(), width: 720, named: "files-card-text-only")
    }
}
