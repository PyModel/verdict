import SwiftUI

struct PanelRow<Trailing: View>: View {
    let title: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer(minLength: 12)
                trailing
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(.rect)
            .background(isHovered ? AnyShapeStyle(.selection.opacity(0.25)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovered = $0 }
    }
}

extension PanelRow where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.init(title: title, action: action) { EmptyView() }
    }
}
