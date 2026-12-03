import SwiftUI

struct UsageHistoryPullDown: View {
    let export: () -> Void
    let confirmClear: () -> Void

    @State private var isOpen = false
    @FocusState private var focusedAction: Action?

    private enum Action { case export, clear }

    var body: some View {
        PopoverTrigger(title: "Usage History", systemImage: "clock.arrow.circlepath", isPresented: $isOpen)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                UsageHistoryActionRow(title: "Export All Usage…", icon: "square.and.arrow.down") {
                    isOpen = false
                    export()
                }
                .focused($focusedAction, equals: .export)

                Divider().padding(.horizontal, 8)

                UsageHistoryActionRow(title: "Clear All Usage…", icon: "trash", role: .destructive) {
                    isOpen = false
                    confirmClear()
                }
                .focused($focusedAction, equals: .clear)
            }
            .padding(6)
            .frame(width: 240)
            .background(InitialFocusClearer())
            .onMoveCommand { direction in
                switch direction {
                case .up: focusedAction = focusedAction == .export ? .clear : .export
                case .down: focusedAction = focusedAction == .clear ? .export : .clear
                default: break
                }
            }
            .onExitCommand { isOpen = false }
        }
    }
}

private struct UsageHistoryActionRow: View {
    let title: LocalizedStringKey
    let icon: String
    var role: ButtonRole?
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title)
            }
            .font(.body)
            .foregroundStyle(role == .destructive ? Color.red : Color.primary)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .contentShape(.rect)
            .background(hovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
