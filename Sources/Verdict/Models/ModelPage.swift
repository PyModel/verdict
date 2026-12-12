import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelPage: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let picker: ModelOnboardingModel

    @State private var modelFileSize: Int64?
    @State private var showsPicker = false

    private var config: ServerConfig { supervisor.config }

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
                    supportsImages: supervisor.supportsImages,
                    actionTitle: supervisor.needsModel ? "Download Model…" : "Change Model…",
                    action: openPicker
                )
                ControlCard {
                    ModelTokenRow(model: picker)
                }
                ControlCard("Runtime configuration") {
                    HStack(spacing: 0) {
                        RuntimeMetric(title: "Tokens per request", value: config.runtimeSizes.tokensPerRequest)
                        Divider()
                        RuntimeMetric(title: "Parallel slots", value: config.parallelSlots)
                        Divider()
                        RuntimeMetric(title: "Total context", value: config.contextSize)
                        Divider()
                        RuntimeMetric(title: "Batch size", value: config.batchSize)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Divider()
                    ModelMemoryRow(supervisor: supervisor)
                    Divider()
                    ControlRow("Unload when idle", detail: "Free memory between requests. Changing this restarts the server.") {
                        IdleUnloadPicker(supervisor: supervisor)
                    }
                    if let recommended = supervisor.recommendedRuntime {
                        Divider()
                        ControlRow("Recommended for this Mac", detail: Self.describe(recommended)) {
                            Button("Use Recommended", action: supervisor.useRecommendedRuntime)
                        }
                    }
                    Divider()
                    ControlRow("KV cache", detail: "FP16 is fastest on Apple M5; Q8_0 cuts memory on 24–36 GB Macs") {
                        Picker("KV cache", selection: $supervisor.kvCacheType) {
                            ForEach(KVCacheType.allCases, id: \.self) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }
                ModelFilesCard(modelPath: config.modelPath, projectorPath: config.mmprojPath)
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Model")
        .sheet(isPresented: $showsPicker) {
            ModelPickerSheet(model: picker)
        }
        .task(id: FilesKey(modelPath: config.modelPath, needsModel: supervisor.needsModel, phase: downloader.phase)) {
            downloader.refreshAll(near: config.modelPath)
            modelFileSize = await supervisor.currentModelFileSize()
        }
    }

    private func openPicker() {
        picker.prepare(selecting: nil)
        showsPicker = true
    }

    private static func describe(_ sizes: RuntimeSizes) -> String {
        "\(sizes.tokensPerRequest.formatted()) tokens per request: \(sizes.contextSize.formatted()) context, \(sizes.parallelSlots) slots, \(sizes.batchSize.formatted()) batch"
    }
}

private struct FilesKey: Equatable {
    let modelPath: String
    let needsModel: Bool
    let phase: ModelDownloader.Phase
}
