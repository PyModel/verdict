import SwiftUI

struct RawResponseSheet: View {
    @Environment(\.dismiss) private var dismiss

    let json: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Raw Response")
                .font(.title2.bold())
                .padding(DashboardMetrics.inset)
            Divider()
            ScrollView {
                Text(json)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DashboardMetrics.inset)
            }
            Divider()
            HStack {
                Button("Copy JSON", action: copy)
                Spacer()
                Button("Done", action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(DashboardMetrics.medium)
        }
        .frame(width: 560, height: 480)
    }

    private func copy() {
        ServerActions.copy(json)
    }

    private func close() {
        dismiss()
    }
}
