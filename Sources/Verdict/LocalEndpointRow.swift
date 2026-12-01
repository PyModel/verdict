import SwiftUI

struct LocalEndpointRow: View {
    let url: URL
    let isNetwork: Bool

    private var address: String {
        url.absoluteString.replacing(/^https?:\/\//, with: "")
    }

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Label(isNetwork ? "Endpoint (also served on your network)" : "Local endpoint", systemImage: isNetwork ? "network" : "lock")
                .foregroundStyle(.secondary)
            Spacer()
            Text(address)
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
        .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
    }
}
