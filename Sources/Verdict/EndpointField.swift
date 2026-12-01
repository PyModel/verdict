import SwiftUI

struct EndpointField: View {
    let url: String
    let isCopied: Bool
    let copy: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Text(url)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, DashboardMetrics.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
                .frame(height: 20)
            Button(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc", action: copy)
                .buttonStyle(.borderless)
                .padding(.horizontal, DashboardMetrics.medium)
        }
        .frame(height: 36)
        .background(.quinary, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                .strokeBorder(.separator.opacity(0.6))
        }
    }
}
