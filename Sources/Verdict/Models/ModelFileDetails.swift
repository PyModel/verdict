import SwiftUI

struct ModelFileDetails: View {
    let modelPath: String
    let projectorPath: String?

    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                FilePathRow(title: "Model weights", path: modelPath)
                FilePathRow(title: "Vision projector", path: projectorPath)
            }
            .padding(.top, DashboardMetrics.small)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("File details")
                Text("Model weights and vision projector")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(DashboardMetrics.large)
    }
}

private struct FilePathRow: View {
    let title: LocalizedStringKey
    let path: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(path.map { URL(filePath: $0).lastPathComponent } ?? "None, text only")
                .font(.callout.monospaced())
                .textSelection(.enabled)
            if let path {
                Text(path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
    }
}
