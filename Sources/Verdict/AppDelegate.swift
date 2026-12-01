import AppKit
import VerdictCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let supervisor = ServerSupervisor(executableURL: Bundle.main.url(forAuxiliaryExecutable: "llama-server"))
    let downloader = ModelDownloader()
    lazy var dashboard = DashboardModel { [supervisor] request in
        let (url, secretFile) = await MainActor.run { (supervisor.config.decisionsURL, supervisor.requestSecretURL) }
        return try await DecisionsClient().send(request, to: url, secretFile: secretFile)
    }
    let updates = UpdateModel(currentVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0")
    private let onboarding = OnboardingWindow()
    private var updateTask: Task<Void, Never>?
    private var openDashboard: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        updateTask = Task { [updates] in
            while !Task.isCancelled {
                await updates.checkIfDue()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
        if supervisor.needsModel {
            showOnboarding()
        } else {
            supervisor.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateTask?.cancel()
        downloader.cancel()
        supervisor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openDashboard?() }
        return true
    }

    func registerDashboardOpener(_ open: @escaping () -> Void) {
        openDashboard = open
    }

    func showOnboarding() {
        onboarding.show(supervisor: supervisor, downloader: downloader)
    }
}
