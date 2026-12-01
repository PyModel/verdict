import SwiftUI
import VerdictCore

struct ServerSummary: View {
    let state: ServerState
    let endpoint: URL
    let port: Int

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.shortTitle)
                        .font(.headline)
                    Text(verbatim: "Port \(port)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "server.rack")
                    .font(.title3)
                    .foregroundStyle(state.indicatorColor)
            }
            if case .failed(let reason) = state {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if !state.isReady {
                Text(state.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, DashboardMetrics.small)
        .accessibilityElement(children: .combine)
        .help(endpoint.absoluteString)
    }
}
