import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelCatalogRow: View {
    let release: ModelRelease
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let showOnboarding: (ModelRelease?) -> Void

    private var isActive: Bool {
        downloader.matches(release, config: supervisor.config)
    }

    private var folderPath: String {
        (downloader.folder(for: release).path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            HStack(spacing: DashboardMetrics.medium) {
                ModelReleaseSummary(release: release, physicalMemory: supervisor.physicalMemoryBytes)
                Spacer()
                status
            }
            if let failure = downloader.phase.failure(for: release.id) {
                Label(failure, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }

    @ViewBuilder
    private var status: some View {
        if case .verifying(release.id, let file) = downloader.phase {
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking \(file)…")
                    .font(.callout)
            }
        } else if isActive {
            Label("In use", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        } else if downloader.isDownloaded(release) {
            Button("Use") {
                downloader.download(release, token: nil) {
                    supervisor.useModel(release)
                }
            }
            .disabled(downloader.isBusy)
        } else if release.isDownloadable {
            Button("Download…") { showOnboarding(release) }
                .disabled(downloader.isBusy)
        } else {
            Text("Place files in \(folderPath)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}
