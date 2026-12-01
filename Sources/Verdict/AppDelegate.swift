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
    let reporter = IssueReporter()
    private let onboarding = OnboardingWindow()
    private var openWindow: ((String) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        updater.start()
        if supervisor.needsModel {
            showOnboarding(from: .welcome)
        } else {
            supervisor.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        downloader.cancel()
        supervisor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openWindow?(DashboardView.windowID) }
        return true
    }

    func registerWindowOpener(_ open: @escaping (String) -> Void) {
        guard openWindow == nil else { return }
        openWindow = open
        Task { await promptForNewCrashes() }
    }

    private func promptForNewCrashes() async {
        guard await reporter.needsCrashPrompt() else { return }
        openWindow?(IssueReporter.windowID)
        NSApp.activate()
    }

    func showOnboarding() {
        showOnboarding(from: .model)
    }

    private func showOnboarding(from step: OnboardingStep) {
        onboarding.show(supervisor: supervisor, downloader: downloader, from: step) { [weak self] in
            self?.openWindow?(DashboardView.windowID)
            NSApp.activate()
        }
    }
}
