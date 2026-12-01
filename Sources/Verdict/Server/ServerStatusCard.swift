import SwiftUI
import VerdictDomain

struct ServerStatusCard: View {
    let state: ServerState
    let configError: String?
    let restart: () -> Void

    var body: some View {
        HStack(spacing: DashboardMetrics.large) {
            Image(systemName: state.symbolName)
                .font(.title2.bold())
                .foregroundStyle(state.indicatorColor)
                .frame(width: 44, height: 44)
                .background(state.indicatorColor.opacity(0.16), in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.shortTitle)
                    .font(.title3.bold())
                Text(state.summary)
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
