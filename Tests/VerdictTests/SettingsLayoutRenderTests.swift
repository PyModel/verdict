import AppKit
import SwiftUI
import Testing
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure
@testable import Verdict

@MainActor
@Suite(.serialized)
struct SettingsLayoutRenderTests {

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

    private func layOut(_ view: some View, named name: String, width: CGFloat = SettingsView.width, appearance: NSAppearance.Name? = nil) throws -> NSSize {
        let host = NSHostingView(rootView: view.frame(width: width).fixedSize(horizontal: false, vertical: true).background(Color(nsColor: .windowBackgroundColor)))
        if let appearance { host.appearance = NSAppearance(named: appearance) }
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
        #expect(local.height <= SettingsView.height, "General settings are \(local.width) × \(local.height)")

        supervisor.shareOnNetwork = true
        for auth in NetworkAuth.allCases {
            supervisor.networkAuth = auth
            let shared = try layOut(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {}), named: "settings-general-network-\(auth.rawValue)")
            #expect(
                shared.height + Self.messageAllowance <= SettingsView.height,
                "General settings signing in with \(auth.title) are \(shared.width) × \(shared.height), leaving no room for the login approval row or an error line"
            )
        }
    }

    private static let messageAllowance: CGFloat = 44

    @Test func theUpdatesPaneFitsItsPage() throws {
        let size = try layOut(UpdatesPane(updater: SoftwareUpdater()), named: "settings-updates", width: SettingsView.compactWidth)
        #expect(size.height <= SettingsView.height, "Updates settings are \(size.width) × \(size.height)")
    }

    @Test func theGeneralPaneRendersInLightMode() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-settings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let supervisor = makeSupervisor(in: folder)
        let size = try layOut(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {}), named: "settings-general-light", appearance: .aqua)
        #expect(size.height <= SettingsView.height)
    }

    @Test func everyTabMeasuresTheSamePageSize() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-settings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "verdict-settings-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let reporter = IssueReporter(
            crashStore: DiagnosticReportsStore(folder: folder.appending(path: "reports")),
            telemetry: URLSessionCrashTelemetry(),
            preferences: UserDefaultsPreferencesStore(defaults: defaults)
        )
        let supervisor = makeSupervisor(in: folder)
        let previous = UserDefaults.standard.string(forKey: SettingsTab.storageKey)
        defer { UserDefaults.standard.set(previous, forKey: SettingsTab.storageKey) }
        var sizes: [String: NSSize] = [:]
        for tab in SettingsTab.allCases {
            UserDefaults.standard.set(tab.rawValue, forKey: SettingsTab.storageKey)
            let view = SettingsView(supervisor: supervisor, updater: SoftwareUpdater(), loginItem: LoginItem(), reporter: reporter, showOnboarding: {})
            sizes[tab.rawValue] = NSHostingView(rootView: view).fittingSize
        }
        #expect(Set(sizes.values.map { "\($0.width)x\($0.height)" }).count == 1, "Settings tabs measure \(sizes)")
        #expect(sizes[SettingsTab.general.rawValue]?.width ?? 0 >= SettingsView.width)
    }

    private func scrollViewCount(_ view: some View) -> Int {
        let host = NSHostingView(rootView: view.frame(height: SettingsView.height))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        var count = 0
        var queue: [NSView] = [host]
        while let next = queue.popLast() {
            if next is NSScrollView { count += 1 }
            queue.append(contentsOf: next.subviews)
        }
        return count
    }

    @Test func noSettingsPaneHasAScrollViewForTheToolbarToShadeOnHover() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verdict-settings-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "verdict-settings-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let reporter = IssueReporter(
            crashStore: DiagnosticReportsStore(folder: folder.appending(path: "reports")),
            telemetry: URLSessionCrashTelemetry(),
            preferences: UserDefaultsPreferencesStore(defaults: defaults)
        )
        let supervisor = makeSupervisor(in: folder)
        #expect(scrollViewCount(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {})) == 0)
        supervisor.shareOnNetwork = true
        #expect(scrollViewCount(GeneralSettingsPane(supervisor: supervisor, loginItem: LoginItem(), showOnboarding: {})) == 0)
        #expect(scrollViewCount(UpdatesPane(updater: SoftwareUpdater())) == 0)
        #expect(scrollViewCount(AboutPane(reporter: reporter)) == 0)
    }

    @Test func theSettingsWindowDrawsNoTitlebarBarOrLine() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        #expect(!window.titlebarAppearsTransparent)
        let host = NSHostingView(rootView: SettingsWindowChrome())
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        #expect(window.titlebarAppearsTransparent)
        #expect(window.titlebarSeparatorStyle == .none)

        window.titlebarAppearsTransparent = false
        window.titlebarSeparatorStyle = .automatic
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(window.titlebarAppearsTransparent, "Reopening the window must keep the titlebar clear")
        #expect(window.titlebarSeparatorStyle == .none)
    }

    @Test func memoryJoinsTheStatusRowInsteadOfAddingOne() {
        #expect(CurrentModelRows.statusTitle("Loaded", memory: nil) == "Loaded")
        let bytes: UInt64 = 3_070_000_000
        #expect(CurrentModelRows.statusTitle("Loaded", memory: bytes) == "Loaded · \(bytes.formatted(.byteCount(style: .memory)))")
    }

    @Test func theSupportNoteFitsItsWindow() throws {
        let size = try layOut(SupportView(open: { _ in }, repositoryURL: AppBuild.repositoryURL, close: {}, optOut: {}), named: "support-note", width: 440)
        #expect(size.width == 440)
        #expect(size.height < 440, "The support note is \(size.width) × \(size.height)")
    }
}
