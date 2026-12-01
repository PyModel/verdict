import SwiftUI
import VerdictDomain

struct ServerStatusCard: View {
    let state: ServerState
    let configError: String?
    let restart: () -> Void

    var body: some View {
        HStack(spacing: DashboardMetrics.large) {
            Image(systemName: state.cardSymbolName)
                .font(.title2.bold())
                .foregroundStyle(state.indicatorColor)
                .frame(width: 44, height: 44)
                .background(state.indicatorColor.opacity(0.16), in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.cardTitle)
                    .font(.title3.bold())
                Text(state.cardDetail)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let configError {
                    Label(configError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: DashboardMetrics.medium)
            Button("Restart", systemImage: "arrow.clockwise", action: restart)
                .controlSize(.large)
                .help("Stop and start the server again")
        }
        .padding(DashboardMetrics.large)
        .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                .strokeBorder(.separator.opacity(0.6))
        }
        .accessibilityElement(children: .contain)
    }
}

private extension ServerState {
    var cardTitle: String {
        switch self {
        case .ready: "Server running"
        case .loading: "Starting"
        case .restarting: "Restarting"
        case .failed: "Server error"
        case .stopped: "Server stopped"
        }
    }

    var cardDetail: String {
        switch self {
        case .ready(images: true): "Ready for text and image requests"
        case .ready(images: false): "Ready for text requests"
        case .loading: "Loading the model…"
        case .restarting(let attempt, let limit): "Restarting after a stop (\(attempt) of \(limit))…"
        case .failed(let reason): reason
        case .stopped: "Not serving requests"
        }
    }

    var cardSymbolName: String {
        switch self {
        case .ready: "checkmark"
        case .loading, .restarting: "hourglass"
        case .failed: "exclamationmark.triangle"
        case .stopped: "stop"
        }
    }
}
