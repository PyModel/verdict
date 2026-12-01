import SwiftUI

struct SidebarAction<Trailing: View>: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        Button(action: action) {
            HStack {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: systemImage)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: DashboardMetrics.small)
                trailing
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

extension SidebarAction where Trailing == EmptyView {
    init(_ title: String, systemImage: String, action: @escaping () -> Void) {
        self.init(title: title, systemImage: systemImage, action: action) { EmptyView() }
    }
}
