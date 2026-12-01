import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingModelStep: View {
    @Bindable var model: ModelOnboardingModel
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                Text("Choose a model")
                    .font(.title.bold())
                Text("Verdict runs Perplexity Decider v1.3 locally on your Mac for text and images. Flash fits every Apple silicon Mac; 27B improves accuracy on Macs with 32 GB or more.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ControlCard {
                ForEach(model.releases) { release in
                    if release.id != model.releases.first?.id {
                        Divider()
                    }
                    OnboardingModelRow(release: release, model: model)
                }
                Divider()
                OnboardingStatusView(
                    phase: model.downloader.phase,
                    serverState: model.selectedIsActive ? model.supervisor.state : .stopped,
                    isDownloaded: model.selectedIsDownloaded
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DashboardMetrics.large)
                .padding(.vertical, DashboardMetrics.medium)
            }
            .padding(.top, DashboardMetrics.medium)

            if model.selectedFit == .insufficient {
                Label(
                    "\(model.selectedRelease.name) needs at least \(model.selectedRelease.minimumMemoryLabel) of memory. This Mac has \(model.physicalMemoryBytes.formatted(.byteCount(style: .memory))).",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.callout)
                .foregroundStyle(.orange)
                .padding(.top, DashboardMetrics.small)
            }

            DisclosureGroup(isExpanded: $model.showsToken) {
                OnboardingTokenSection(model: model)
                    .padding(.top, DashboardMetrics.small)
            } label: {
                HStack {
                    Text("Hugging Face token (optional)")
                    if model.hasSavedToken {
                        Text("Saved")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.top, DashboardMetrics.medium)

            if let tokenError = model.tokenError {
                Label(tokenError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .padding(.top, DashboardMetrics.small)
            }

            Spacer(minLength: DashboardMetrics.medium)

            HStack {
                if !model.downloader.isBusy {
                    Button("Back", action: back)
                }
                Spacer()
                OnboardingFooterActions(model: model, next: next)
            }
        }
        .task {
            model.loadState()
        }
        .onChange(of: model.isSelectedReady) { _, ready in
            if ready, model.startedHere { next() }
        }
    }
}
