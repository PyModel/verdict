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
    let updater = SoftwareUpdater()
    private let onboarding = OnboardingWindow()
    private var openDashboard: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        updater.start()
        if supervisor.needsModel {
            showOnboarding()
        } else {
            supervisor.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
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
