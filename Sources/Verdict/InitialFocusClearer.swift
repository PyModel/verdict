import AppKit
import SwiftUI

struct InitialFocusClearer: NSViewRepresentable {
    func makeNSView(context: Context) -> ClearingView {
        ClearingView()
    }

    func updateNSView(_ nsView: ClearingView, context: Context) {}

    final class ClearingView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async {
                window.makeFirstResponder(nil)
            }
        }
    }
}
