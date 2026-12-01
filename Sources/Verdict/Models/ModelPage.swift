import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelPage: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let showOnboarding: (ModelRelease?) -> Void

    @Environment(\.desktopServices) private var desktop
    @State private var modelFileSize: Int64?
    @State private var localModelError: String?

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
                    action: { showOnboarding(nil) }
                )
                ControlCard("Available models") {
                    ForEach(downloader.releases) { release in
                        if release.id != downloader.releases.first?.id {
                            Divider()
                        }
                        ModelCatalogRow(
                            release: release,
                            supervisor: supervisor,
                            downloader: downloader,
                            showOnboarding: showOnboarding
                        )
                    }
                }
                ControlCard("Runtime configuration") {
                    HStack(spacing: 0) {
                        RuntimeMetric(title: "Context size", value: config.contextSize)
                        Divider()
                        RuntimeMetric(title: "Parallel slots", value: config.parallelSlots)
                        Divider()
                        RuntimeMetric(title: "Batch size", value: config.batchSize)
                    }
                    .fixedSize(horizontal: false, vertical: true)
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
                ControlCard("Model files") {
                    ModelFileDetails(modelPath: config.modelPath, projectorPath: config.mmprojPath)
                    Divider()
                        .padding(.horizontal, DashboardMetrics.large)
                    HStack(spacing: DashboardMetrics.large) {
                        Button("Show Model Files in Finder", systemImage: "folder", action: showModelFiles)
                            .buttonStyle(.link)
                        Button("Choose Local GGUF…", systemImage: "doc.badge.plus", action: chooseLocalModel)
                            .buttonStyle(.link)
                            .disabled(downloader.isBusy)
                    }
                    .padding(.horizontal, DashboardMetrics.large)
                    .padding(.vertical, DashboardMetrics.medium)
                    if let localModelError {
                        Label(localModelError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                            .padding(.horizontal, DashboardMetrics.large)
                            .padding(.bottom, DashboardMetrics.medium)
                    }
                }
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Model")
        .task(id: config.modelPath) {
            downloader.refreshAll()
            modelFileSize = await supervisor.currentModelFileSize()
        }
    }

    private func showModelFiles() {
        desktop.revealModelFiles(at: supervisor.config.modelPath)
    }

    private func chooseLocalModel() {
        guard let modelURL = desktop.chooseLocalModelURL() else { return }
        do {
            localModelError = nil
            guard let release = try supervisor.useLocalModel(at: modelURL) else { return }
            downloader.download(release, token: nil) {
                supervisor.useModel(release)
            }
        } catch {
            localModelError = error.localizedDescription
        }
    }
}
