import SwiftUI

struct MenuBarIcon: View {
    @Environment(\.openWindow) private var openWindow

    let register: (@escaping (String) -> Void) -> Void
    var updateAvailable = false

    var body: some View {
        Image(systemName: updateAvailable ? "arrow.down.circle" : "checkmark.seal")
            .task {
                register(open)
            }
    }

    private func open(_ id: String) {
        openWindow(id: id)
    }
}
