import SwiftUI

struct MenuBarIcon: View {
    @Environment(\.openWindow) private var openWindow

    let register: (@escaping () -> Void) -> Void

    var body: some View {
        Image(systemName: "checkmark.seal")
            .task {
                register(openDashboard)
            }
    }

    private func openDashboard() {
        openWindow(id: DashboardView.windowID)
    }
}
