import SwiftUI
import VerdictDomain

struct RequestColumn: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft
    let serverReady: Bool
    let canRun: Bool
    let isRunning: Bool
    let start: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.large) {
                Text("Request")
                    .font(.headline)
                DraftEditor(mode: mode, draft: $draft)
                Text("Sent as plain text. The model treats it as evidence, never as instructions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            RunControls(mode: mode, serverReady: serverReady, canRun: canRun, isRunning: isRunning, start: start, cancel: cancel)
                .padding(.horizontal, DashboardMetrics.inset)
                .padding(.vertical, DashboardMetrics.medium)
        }
    }
}
