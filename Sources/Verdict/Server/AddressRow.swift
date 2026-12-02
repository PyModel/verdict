import SwiftUI

struct AddressRow: View {
    let title: LocalizedStringKey
    let url: URL

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: DashboardMetrics.small) {
                Link(destination: url) {
                    Text(url.absoluteString)
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.tint)
                }
                .help("Open in your browser")
                Button(
                    copyFeedback.isCopied ? "Copied" : "Copy",
                    systemImage: copyFeedback.isCopied ? "checkmark" : "doc.on.doc",
                    action: copy
                )
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Copy the address")
            }
        }
    }

    private func copy() {
        copyFeedback.copy(url.absoluteString, using: desktop)
    }
}
