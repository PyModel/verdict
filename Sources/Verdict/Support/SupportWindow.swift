import AppKit
import SwiftUI
import VerdictApplication

@MainActor
final class SupportWindow {
    private var window: NSWindow?

    func show(prompt: SupportPrompt, desktop: any DesktopServices, reportIssue: @escaping () -> Void) {
        let view = SupportView(
            openRepository: { [weak self] in
                desktop.openRepository()
                self?.close()
            },
            reportIssue: { [weak self] in
                self?.close()
                reportIssue()
            },
            close: { [weak self] in self?.close() },
            optOut: { [weak self] in
                prompt.optOut()
                self?.close()
            }
        )
        let controller = NSHostingController(rootView: view)
        let window = window ?? NSWindow(contentViewController: controller)
        window.contentViewController = controller
        window.title = "Thank You"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        prompt.markShown()
        window.orderFrontRegardless()
    }

    private func close() {
        window?.close()
    }
}
