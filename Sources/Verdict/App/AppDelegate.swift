import AppKit
import os
import VerdictApplication
import VerdictDomain

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let container = AppContainer.live()
    private let onboarding = OnboardingWindow()
    private let support = SupportWindow()
    private var openWindow: ((String) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        container.updater.start()
        if container.supervisor.needsModel {
            showOnboarding(from: .welcome)
        } else {
            container.supervisor.start()
            scheduleSupportPrompt()
        }
    }

    private func scheduleSupportPrompt() {
        container.supportPrompt.recordLaunch()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(90))
            while !Task.isCancelled {
                self?.showSupportPromptIfQuiet()
                try? await Task.sleep(for: .seconds(6 * 60 * 60))
            }
        }
    }

    private func showSupportPromptIfQuiet() {
        guard !NSApp.isActive, container.supervisor.state.isReady, container.supportPrompt.isDue() else { return }
        support.show(prompt: container.supportPrompt, desktop: container.desktop) { [weak self] in
            guard let self else { return }
            container.reporter.kind = .bug
            openWindow?(ReportIssueView.windowID)
            WindowRaiser.raise(windowID: ReportIssueView.windowID)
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
        do {
            guard try await container.reporter.processNewCrashes() else { return }
        } catch {
            Logger(subsystem: "com.pymodel.verdict", category: "crash-reports")
                .error("Could not read crash reports: \(error.localizedDescription, privacy: .public)")
            return
        }
        openWindow?(ReportIssueView.windowID)
        WindowRaiser.raise(windowID: ReportIssueView.windowID)
    }

    func showOnboarding() {
        showOnboarding(from: .model)
    }

    private func showOnboarding(from step: OnboardingStep) {
        container.onboarding.prepare(selecting: nil)
        onboarding.show(
            supervisor: container.supervisor,
            onboardingModel: container.onboarding,
            desktop: container.desktop,
            from: step
        ) { [weak self] in
            self?.openWindow?(DashboardView.windowID)
            WindowRaiser.raise(windowID: DashboardView.windowID)
        }
    }
}
