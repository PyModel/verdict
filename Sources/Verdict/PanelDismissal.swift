import AppKit
import SwiftUI

struct PanelDismissal: NSViewRepresentable {
    func makeNSView(context: Context) -> DismissingView {
        DismissingView()
    }

    func updateNSView(_ nsView: DismissingView, context: Context) {}

    final class DismissingView: NSView {
        private var clickMonitor: Any?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopWatching()
            guard let window else { return }
            observers = [
                NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.dismiss() }
                },
            ]
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        }

        override func removeFromSuperview() {
            stopWatching()
            super.removeFromSuperview()
        }

        private func dismiss() {
            guard let window, window.isVisible else { return }
            window.close()
        }

        private func stopWatching() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            if let clickMonitor {
                NSEvent.removeMonitor(clickMonitor)
            }
            clickMonitor = nil
        }
    }
}
