import AppKit
import SwiftUI

struct SettingsWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> ChromeView {
        ChromeView()
    }

    func updateNSView(_ nsView: ChromeView, context: Context) {
        nsView.apply()
    }

    final class ChromeView: NSView {
        private static let reapplyOn: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didBecomeMainNotification,
            NSWindow.didResignKeyNotification,
        ]

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            for name in Self.reapplyOn {
                NotificationCenter.default.removeObserver(self, name: name, object: window)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            for name in Self.reapplyOn {
                NotificationCenter.default.addObserver(self, selector: #selector(windowChanged), name: name, object: window)
            }
            apply()
        }

        @objc private func windowChanged(_ notification: Notification) {
            apply()
        }

        func apply() {
            guard let window else { return }
            if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
            if window.titlebarSeparatorStyle != .none { window.titlebarSeparatorStyle = .none }
        }
    }
}
