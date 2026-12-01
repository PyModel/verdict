import AppKit
import SwiftUI
import VerdictApplication

@MainActor
final class OnboardingWindow {
    private var window: NSWindow?

    func show(
        supervisor: ServerSupervisor,
        onboardingModel: ModelOnboardingModel,
        desktop: any DesktopServices,
        from start: OnboardingStep,
        openDashboard: @escaping () -> Void
    ) {
        onboardingModel.loadState()
        if window?.isVisible != true {
            let view = OnboardingView(
                supervisor: supervisor,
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
