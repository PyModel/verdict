import AppKit
import SwiftUI
import VerdictCore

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
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
