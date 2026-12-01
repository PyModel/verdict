import AppKit

@MainActor
enum WindowRaiser {
    static let settingsIdentifier = "com_apple_SwiftUI_Settings_window"

    static func raise(windowID: String) {
        raise { $0.identifier?.rawValue.hasPrefix(windowID) == true }
    }

    static func raiseSettings() {
        raise(windowID: settingsIdentifier)
    }

    private static func raise(matching isTarget: @escaping @MainActor (NSWindow) -> Bool, attempt: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSApp.activate()
            if let window = NSApp.windows.first(where: { isTarget($0) && $0.isVisible }) {
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
            } else if attempt < 20 {
                raise(matching: isTarget, attempt: attempt + 1)
            }
        }
    }
}
