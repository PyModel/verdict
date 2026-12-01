import SwiftUI
import VerdictCore

struct RequestColumn: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                Text("Request")
                    .font(.headline)
                DraftEditor(mode: mode, draft: $draft)
                Text("Sent as plain text. The model treats it as evidence, never as instructions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(DashboardMetrics.large)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
