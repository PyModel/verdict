import AppKit
import SwiftUI
import VerdictApplication
import VerdictDomain

@MainActor
final class OnboardingWindow {
    private var window: NSWindow?

    func show(
        onboardingModel: ModelOnboardingModel,
        desktop: any DesktopServices,
        from start: OnboardingStep,
        openDashboard: @escaping (DashboardDestination) -> Void
    ) {
        if window?.isVisible != true {
            let view = OnboardingView(
                onboardingModel: onboardingModel,
                start: start,
                openDashboard: openDashboard
            ) { [weak self] in
                self?.window?.close()
            }
            .environment(\.desktopServices, desktop)
            let controller = NSHostingController(rootView: view)
            if let window {
                window.contentViewController = controller
            } else {
                let window = NSWindow(contentViewController: controller)
                window.title = "Welcome to Verdict"
                window.titlebarAppearsTransparent = true
                window.styleMask = [.titled, .closable, .fullSizeContentView]
                window.isReleasedWhenClosed = false
                self.window = window
            }
            window?.center()
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
