import AppKit
import VerdictApplication

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let container = AppContainer.live()
    private let onboarding = OnboardingWindow()
    private var openWindow: ((String) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        container.updater.start()
        if container.supervisor.needsModel {
            showOnboarding(from: .welcome)
        } else {
            container.supervisor.start()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        container.downloader.cancel()
        container.supervisor.stop()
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
        guard await container.reporter.needsCrashPrompt() else { return }
        openWindow?(IssueReporter.windowID)
        NSApp.activate()
    }

    func showOnboarding() {
        showOnboarding(from: .model)
    }

    private func showOnboarding(from step: OnboardingStep) {
        onboarding.show(
            supervisor: container.supervisor,
            onboardingModel: container.makeOnboardingModel(),
            desktop: container.desktop,
            from: step
        ) { [weak self] in
            self?.openWindow?(DashboardView.windowID)
            NSApp.activate()
        }
    }
}
