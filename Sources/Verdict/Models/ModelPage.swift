import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelPage: View {
    @Bindable var supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let showOnboarding: () -> Void

    @Environment(\.desktopServices) private var desktop
    @State private var modelFileSize: Int64?

    private var config: ServerConfig { supervisor.config }
    private var physicalMemory: UInt64 { supervisor.physicalMemoryBytes }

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
                ControlCard("Available models") {
                    ForEach(Array(downloader.releases.enumerated()), id: \.element.id) { index, release in
                        if index > 0 {
                            Divider()
                        }
                        catalogRow(for: release)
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
                    }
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
            downloader.refreshAll()
            modelFileSize = await supervisor.currentModelFileSize()
        }
    }

    private func catalogRow(for release: ModelRelease) -> some View {
        let isActive = downloader.matches(release, config: config)
        let isDownloaded = downloader.isDownloaded(release)
        let fit = release.memoryFit(forPhysicalMemory: physicalMemory)
        return HStack(spacing: DashboardMetrics.medium) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: DashboardMetrics.small) {
                    Text(release.name)
                        .font(.headline)
                    if fit == .insufficient {
                        Text("\(release.minimumMemoryLabel)+ RAM")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Text("\(release.summary) · \(release.downloadSize.formatted(.byteCount(style: .file)))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isActive {
                Label("Active", systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.green)
            } else if isDownloaded {
                Button("Use") {
                    supervisor.useModel(release, applyRuntimeDefaults: true)
                }
                .disabled(downloader.isBusy)
            } else if release.isDownloadable {
                Button("Download…", action: showOnboarding)
                    .disabled(downloader.isBusy)
            } else {
                Text("Place in ~/models/gguf")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }

    private func showModelFiles() {
        desktop.revealModelFiles(at: supervisor.config.modelPath)
    }

    private func chooseLocalModel() {
        if let modelURL = desktop.chooseLocalModelURL() {
            supervisor.useLocalModel(at: modelURL)
        }
    }
}
