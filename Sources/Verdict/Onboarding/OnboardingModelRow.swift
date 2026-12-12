import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingModelRow: View {
    let release: ModelRelease
    let model: ModelOnboardingModel

    private var isSelected: Bool {
        release.id == model.selectedRelease.id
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
                switch model.rowStatus(for: release) {
                case .inUse:
                    ConfiguredModelLabel(running: model.isServerRunning)
                case .onDisk:
                    Text("On disk")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                case .localOnly:
                    Text("Add files")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                case .notDownloaded:
                    EmptyView()
                }
            }
            .padding(.horizontal, DashboardMetrics.large)
            .padding(.vertical, DashboardMetrics.medium)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ConfiguredModelLabel: View {
    let running: Bool

    var body: some View {
        if running {
            Label("In use", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        } else {
            Text("Configured")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
