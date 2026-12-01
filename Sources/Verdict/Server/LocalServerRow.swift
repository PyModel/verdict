import SwiftUI
import VerdictDomain

struct LocalServerRow: View {
    let state: ServerState
    var asleep = false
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
                    StatusDot(title: Self.statusLine(for: state, asleep: asleep), color: state.indicatorColor)
                        .lineLimit(2)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    static func statusLine(for state: ServerState, asleep: Bool = false) -> String {
        switch state {
        case .failed(let reason): "Failed: " + reason
        case .ready where asleep: "Sleeping to free memory. The next request wakes it."
        default: state.summary
        }
    }
}
