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
                    Label("In use", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                case .onDisk:
                    Text("On disk")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                case .localOnly:
                    Text("Local only")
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
