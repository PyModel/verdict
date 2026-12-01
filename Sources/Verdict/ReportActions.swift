import SwiftUI

struct ReportActions: View {
    let status: String?
    let canSend: Bool
    let canOpen: Bool
    let cancel: () -> Void
    let send: () -> Void
    let open: () -> Void

    var body: some View {
        HStack(spacing: DashboardMetrics.small) {
            if let status {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Cancel", action: cancel)
                .keyboardShortcut(.cancelAction)
            if canSend {
                Button("Send Report", action: send)
                    .help("Send the crash summary to verdict.pymodel.com")
            }
            Button("Open in GitHub…", action: open)
                .keyboardShortcut(.defaultAction)
                .disabled(!canOpen)
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }
}
