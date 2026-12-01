import SwiftUI

struct CommandBlock: View {
    let text: String

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()

    var body: some View {
        HStack(alignment: .top, spacing: DashboardMetrics.medium) {
            Text(text)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: copy) {
                CopyIcon(isCopied: copyFeedback.isCopied)
            }
            .buttonStyle(.borderless)
            .help(copyFeedback.isCopied ? "Copied" : "Copy")
        }
        .padding(DashboardMetrics.medium)
        .background(.quinary, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                .strokeBorder(.separator.opacity(0.6))
        }
    }

    private func copy() {
        copyFeedback.copy(text, using: desktop)
    }
}
