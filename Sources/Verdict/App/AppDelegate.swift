import AppKit
import os
import VerdictApplication
import VerdictDomain

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let container = AppContainer.live()
    lazy var quick = QuickDecision(gateway: container.dashboard.gateway)
    private var pendingQuickDecision = false
    private let onboarding = OnboardingWindow()
    private let support = SupportWindow()
    private var pendingDashboardDestination: DashboardDestination?
    private var openWindow: ((String) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        DecisionIntent.configure(gateway: container.dashboard.gateway) { [weak self] in
            self?.container.supervisor.state.isReady == true
        }
        DecisionHotKey.shared.open = { [weak self] in self?.showQuickDecision() }
        DecisionHotKey.shared.start()
        container.updater.start()
        let firstLaunch = container.supportPrompt.recordLaunch()
        let needsModel = container.supervisor.needsModel
        if firstLaunch || needsModel { showOverview() }
        if !needsModel { container.supervisor.start() }
        scheduleSupportPrompt()
    }

    private func scheduleSupportPrompt() {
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
        support.show(prompt: container.supportPrompt)
    }

    func applicationWillTerminate(_ notification: Notification) {
        container.downloader.cancel()
        container.supervisor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        if container.supervisor.needsModel {
            showOverview()
        } else {
            openWindow?(DashboardView.windowID)
        }
        return true
    }

    func registerWindowOpener(_ open: @escaping (String) -> Void) {
        guard openWindow == nil else { return }
        openWindow = open
        if let pendingDashboardDestination { showDashboard(pendingDashboardDestination) }
        if pendingQuickDecision { showQuickDecision() }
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

    func showQuickDecision() {
        guard let openWindow else {
            pendingQuickDecision = true
            return
        }
        pendingQuickDecision = false
        openWindow(QuickDecision.windowID)
        WindowRaiser.raise(windowID: QuickDecision.windowID)
    }

    @objc func decideSelection(_ board: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            application(NSApp, open: urls)
            return
        }
        do {
            try quick.receive(board.string(forType: .string) ?? "")
            showQuickDecision()
        } catch let failure {
            error.pointee = failure.localizedDescription as NSString
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        showQuickDecision()
        quick.receive(urls, supportsImages: container.supervisor.supportsImages)
    }

    private func showOverview() {
        showDashboard(.usage)
    }

    private func showDashboard(_ destination: DashboardDestination) {
        container.dashboard.destination = destination
        guard let openWindow else {
            pendingDashboardDestination = destination
            return
        }
        pendingDashboardDestination = nil
        openWindow(DashboardView.windowID)
        WindowRaiser.raise(windowID: DashboardView.windowID)
    }

    func showOnboarding() {
        if container.supervisor.needsModel {
            UserDefaults.standard.removeObject(forKey: OverviewSetupView.skippedKey)
            showOverview()
        } else {
            showOnboarding(from: .model)
        }
    }

    private func showOnboarding(from step: OnboardingStep) {
        container.onboarding.prepare(selecting: nil)
        onboarding.show(
            onboardingModel: container.onboarding,
            desktop: container.desktop,
            from: step
        ) { [weak self] destination in
            self?.showDashboard(destination)
        }
    }
}
