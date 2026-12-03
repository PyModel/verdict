import SwiftUI

struct PopoverTrigger: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Binding var isPresented: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                Label(title, systemImage: systemImage)
                    .labelStyle(.titleAndIcon)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .font(.system(size: 13))
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(minHeight: 32)
            .contentShape(.rect)
            .background(isEnabled && (hovered || isPresented) ? AnyShapeStyle(.quinary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(title)
        .onKeyPress(.downArrow) {
            isPresented = true
            return .handled
        }
    }
}
