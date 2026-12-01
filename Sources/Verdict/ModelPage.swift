import SwiftUI
import VerdictCore

struct ModelPage: View {
    let supervisor: ServerSupervisor
    let showOnboarding: () -> Void

    @State private var modelFileSize: Int64?

    private var config: ServerConfig { supervisor.config }

    private var supportsImages: Bool {
        if case .ready(let images) = supervisor.state { images } else { config.mmprojPath != nil }
    }

    private var metadata: String {
        let size = modelFileSize.map { $0.formatted(.byteCount(style: .file)) } ?? (supervisor.needsModel ? "Not downloaded" : nil)
        return ["GGUF", config.modelVariant, size].compactMap(\.self).joined(separator: " · ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Model", subtitle: "Manage your local inference model and runtime.")
                ModelIdentityCard(
                    name: config.modelAlias,
                    metadata: metadata,
                    supportsImages: supportsImages,
                    actionTitle: supervisor.needsModel ? "Download Model…" : "Change Model…",
                    action: showOnboarding
                )
                ControlCard("Runtime configuration") {
                    HStack(spacing: 0) {
                        RuntimeMetric(title: "Context size", value: config.contextSize)
                        Divider()
                        RuntimeMetric(title: "Parallel slots", value: config.parallelSlots)
                        Divider()
                        RuntimeMetric(title: "Batch size", value: config.batchSize)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                ControlCard("Model files") {
                    ModelFileDetails(modelPath: config.modelPath, projectorPath: config.mmprojPath)
                    Divider()
                        .padding(.horizontal, DashboardMetrics.large)
                    Button("Show Model Files in Finder", systemImage: "folder", action: showModelFiles)
                        .buttonStyle(.link)
                        .padding(.horizontal, DashboardMetrics.large)
                        .padding(.vertical, DashboardMetrics.medium)
                }
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Model")
        .task(id: config.modelPath) {
            await loadFileSize()
        }
    }

    private func showModelFiles() {
        ServerActions.showModelFiles(of: supervisor)
    }

    private func loadFileSize() async {
        let path = config.modelPath
        modelFileSize = await Task.detached {
            (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? nil
        }.value
    }
}
