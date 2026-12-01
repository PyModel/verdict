import SwiftUI

struct AddressRow: View {
    let title: LocalizedStringKey
    let url: URL

    @State private var copied = false

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: DashboardMetrics.small) {
                Link(destination: url) {
                    Text(url.absoluteString)
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .help("Open in your browser")
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc", action: copy)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Copy the address")
            }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func copy() {
        ServerActions.copy(url.absoluteString)
        copied = true
    }
}
