import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelCatalogRow: View {
    let release: ModelRelease
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let showOnboarding: () -> Void

    private var isActive: Bool {
        downloader.matches(release, config: supervisor.config)
    }

    private var isDownloaded: Bool {
        downloader.isDownloaded(release)
    }

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            ModelReleaseSummary(release: release, physicalMemory: supervisor.physicalMemoryBytes)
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
}
