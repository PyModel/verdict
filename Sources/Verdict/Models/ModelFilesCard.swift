import SwiftUI

struct ModelFilesCard: View {
    let modelPath: String
    let projectorPath: String?

    @Environment(\.desktopServices) private var desktop

    var body: some View {
        ControlCard("Model files") {
            FileRow(title: "Model weights", path: modelPath.isEmpty ? nil : modelPath, missing: "Not chosen yet", reveal: reveal)
            Divider()
                .padding(.leading, DashboardMetrics.large)
            FileRow(title: "Vision projector", path: projectorPath, missing: "None, text only", reveal: reveal)
        }
    }

    private func reveal(_ path: String) {
        desktop.revealModelFiles(at: path)
    }
}

private struct FileRow: View {
    let title: LocalizedStringKey
    let path: String?
    let missing: LocalizedStringKey
    let reveal: (String) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: DashboardMetrics.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let path {
                    Text(URL(filePath: path).lastPathComponent)
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text((path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(path)
                } else {
                    Text(missing)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: DashboardMetrics.medium)
            if let path {
                Button("Show in Finder", systemImage: "folder") { reveal(path) }
                    .labelStyle(.titleAndIcon)
                    .fixedSize()
            }
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }
}
