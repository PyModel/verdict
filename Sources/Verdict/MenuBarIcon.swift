import SwiftUI

struct MenuBarIcon: View {
    @Environment(\.openWindow) private var openWindow

    let register: (@escaping (String) -> Void) -> Void

    var body: some View {
        Image(systemName: "checkmark.seal")
            .task {
                register(open)
            }
    }

    private func open(_ id: String) {
        openWindow(id: id)
    }
}
