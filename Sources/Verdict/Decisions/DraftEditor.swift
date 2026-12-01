import SwiftUI
import VerdictDomain

struct DraftEditor: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            ForEach(mode.fields) { field in
                DraftFieldEditor(field: field, text: $draft[field])
            }
        }
    }
}
