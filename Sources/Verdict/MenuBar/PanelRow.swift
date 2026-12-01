import SwiftUI

struct PanelRow<Trailing: View>: View {
    let title: LocalizedStringKey
    var closesPanel = true
    let action: () -> Void
    @ViewBuilder let trailing: Trailing

    @Environment(\.menuPanel) private var menuPanel
    @State private var isHovered = false

    var body: some View {
        Button {
            if closesPanel { menuPanel?.close() }
            action()
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(isHovered ? Self.highlightedText : AnyShapeStyle(.primary))
                Spacer(minLength: 12)
                trailing
                    .foregroundStyle(isHovered ? Self.highlightedText : AnyShapeStyle(.secondary))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(.rect)
            .background(isHovered ? Self.highlight : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovered = $0 }
    }

    private static var highlight: AnyShapeStyle {
        AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor))
    }

    private static var highlightedText: AnyShapeStyle {
        AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
    }
}

extension PanelRow where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, closesPanel: Bool = true, action: @escaping () -> Void) {
        self.init(title: title, closesPanel: closesPanel, action: action) { EmptyView() }
    }
}
