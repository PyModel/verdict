import SwiftUI
import VerdictDomain

struct LocalServerRow: View {
    let state: ServerState
    let restart: () -> Void

    var body: some View {
        LabeledContent {
            Button("Restart", action: restart)
                .fixedSize()
                .help("Stop and start the server again")
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                Image(systemName: "server.rack")
                    .font(.title3)
                    .foregroundStyle(state.indicatorColor)
                    .frame(width: 32, height: 32)
                    .background(state.indicatorColor.opacity(0.15), in: .rect(cornerRadius: 7))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local Server")
                        .font(.headline)
                    StatusDot(title: Self.statusLine(for: state), color: state.indicatorColor)
                        .lineLimit(2)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    static func statusLine(for state: ServerState) -> String {
        if case .failed(let reason) = state { "Failed: " + reason } else { state.summary }
    }
}
