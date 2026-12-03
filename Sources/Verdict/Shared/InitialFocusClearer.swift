import AppKit
import SwiftUI

struct InitialFocusClearer: NSViewRepresentable {
    var onClose: @MainActor () -> Void = {}

    func makeNSView(context: Context) -> ClearingView {
        ClearingView(onClose: onClose)
    }

    func updateNSView(_ nsView: ClearingView, context: Context) {
        nsView.onClose = onClose
    }

    final class ClearingView: NSView {
        var onClose: @MainActor () -> Void
        private var clearsOnNextKey = false
        private var observers: [NSObjectProtocol] = []

        init(onClose: @escaping @MainActor () -> Void) {
            self.onClose = onClose
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            observers = [
                NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { [weak self] in self?.windowWillClose() }
                },
                NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
                    DispatchQueue.main.async { [weak self] in self?.windowDidBecomeKey() }
                },
            ]
            clearFocus()
        }

        private func windowWillClose() {
            clearsOnNextKey = true
            onClose()
        }

        private func windowDidBecomeKey() {
            guard clearsOnNextKey else { return }
            clearsOnNextKey = false
            clearFocus()
        }

        private func clearFocus() {
            DispatchQueue.main.async { [weak self] in
                self?.window?.makeFirstResponder(nil)
            }
        }
    }
}
