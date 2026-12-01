import SwiftUI

struct CommandBlock: View {
    let text: String

    @Environment(\.desktopServices) private var desktop
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: DashboardMetrics.medium) {
            Text(text)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: copy) {
                CopyIcon(isCopied: copied)
            }
            .buttonStyle(.borderless)
            .help(copied ? "Copied" : "Copy")
        }
        .padding(DashboardMetrics.medium)
        .background(.quinary, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                .strokeBorder(.separator.opacity(0.6))
        }
        .task(id: copied) {
            await resetCopied()
        }
    }

    private func copy() {
        desktop.copyToClipboard(text)
        copied = true
    }

    private func resetCopied() async {
        guard copied else { return }
        try? await Task.sleep(for: .seconds(1.5))
        copied = false
    }
}
