import AppKit
import SwiftUI
import VerdictCore

/// Hosts the onboarding view in a window. A menu bar app has no main window, so it opens this one itself.
@MainActor
final class OnboardingWindow {
    private var window: NSWindow?

    func show(supervisor: ServerSupervisor, downloader: ModelDownloader) {
        downloader.refresh(.deciderFlash)
        if window == nil {
            let view = OnboardingView(supervisor: supervisor, downloader: downloader) { [weak self] in
                self?.window?.close()
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Verdict"
            window.styleMask = [.titled, .closable]
            // Kept after closing, so reopening shows a running download.
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
