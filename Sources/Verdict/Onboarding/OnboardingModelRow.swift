import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingModelRow: View {
    let release: ModelRelease
    let model: ModelOnboardingModel

    private var isSelected: Bool {
        release.id == model.selectedRelease.id
    }

    private var isDownloaded: Bool {
        model.downloader.isDownloaded(release)
    }

    private var isActive: Bool {
        model.downloader.matches(release, config: model.supervisor.config)
    }

    var body: some View {
        Button {
            model.select(release)
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
                ModelReleaseSummary(release: release, physicalMemory: model.physicalMemoryBytes)
                Spacer()
                if isActive, model.supervisor.state.isReady {
                    Label("Active", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                } else if isDownloaded {
                    Text("On disk")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if !release.isDownloadable {
                    Text("Local only")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, DashboardMetrics.large)
            .padding(.vertical, DashboardMetrics.medium)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(model.downloader.isBusy)
    }
}
