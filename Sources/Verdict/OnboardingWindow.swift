import AppKit
import SwiftUI
import VerdictCore

@MainActor
final class OnboardingWindow {
    private var window: NSWindow?

    func show(supervisor: ServerSupervisor, downloader: ModelDownloader, from start: OnboardingStep, openDashboard: @escaping () -> Void) {
        downloader.refresh(.deciderFlash)
        if window?.isVisible != true {
            let view = OnboardingView(supervisor: supervisor, downloader: downloader, start: start, openDashboard: openDashboard) { [weak self] in
                self?.window?.close()
            }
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
