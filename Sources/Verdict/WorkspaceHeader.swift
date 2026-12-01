import SwiftUI
import VerdictCore

struct WorkspaceHeader: View {
    let mode: VerificationMode
    let endpoint: URL
    let serverReady: Bool
    let canRun: Bool
    let isRunning: Bool
    let start: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: DashboardMetrics.large) {
            VStack(alignment: .leading, spacing: DashboardMetrics.small) {
                Text(mode.title)
                    .font(.largeTitle.bold())
                Text(mode.summary)
                    .foregroundStyle(.secondary)
                HStack(spacing: DashboardMetrics.small) {
                    Text(verbatim: "POST \(endpoint.path())")
                        .font(.callout.monospaced())
                        .padding(.horizontal, DashboardMetrics.small)
                        .padding(.vertical, DashboardMetrics.tight)
                        .background(.quaternary, in: .rect(cornerRadius: 6))
                        .textSelection(.enabled)
                    Text(mode.toolName)
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            RunControls(mode: mode, serverReady: serverReady, canRun: canRun, isRunning: isRunning, start: start, cancel: cancel)
        }
        .padding(DashboardMetrics.inset)
    }
}
