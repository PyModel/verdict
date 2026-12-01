import AppKit
import SwiftUI

extension EnvironmentValues {
    @Entry var menuPanel: MenuPanel?
}

@MainActor
final class MenuPanel {
    fileprivate weak var window: NSWindow?

    func close() {
        guard let window, window.isVisible else { return }
        window.close()
    }
}

struct PanelDismissal: NSViewRepresentable {
    let panel: MenuPanel

    func makeNSView(context: Context) -> DismissingView {
        DismissingView(panel: panel)
    }

    func updateNSView(_ nsView: DismissingView, context: Context) {}

    final class DismissingView: NSView {
        private let panel: MenuPanel
        private var clickMonitor: Any?
        private var observers: [NSObjectProtocol] = []

        init(panel: MenuPanel) {
            self.panel = panel
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopWatching()
            guard let window else { return }
            panel.window = window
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
            panel.close()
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
