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
                Text("Download Decider Flash or Clef 2 Q4, or use files already on your Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ModelSetupScrollView(model: model) {
                VStack(alignment: .leading, spacing: 0) {
                    ControlCard {
                        ForEach(model.releases) { release in
                            if release.id != model.releases.first?.id {
                                Divider()
                            }
                            ModelSetupRow(release: release, model: model)
                        }
                        Divider()
                        OnboardingStatusView(model: model)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, DashboardMetrics.large)
                            .padding(.vertical, DashboardMetrics.medium)
                    }

                    if model.selectedFit == .insufficient {
                        Label(
                            "\(model.selectedRelease.name) needs at least \(model.selectedRelease.minimumMemoryLabel) of memory. This Mac has \(model.physicalMemoryBytes.formatted(.byteCount(style: .memory))).",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .padding(.top, DashboardMetrics.small)
                    }

                    if let tokenError = model.selectionError {
                        Label(tokenError, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .padding(.top, DashboardMetrics.small)
                    }
                }
            }
            .padding(.top, DashboardMetrics.medium)
            .padding(.bottom, DashboardMetrics.medium)

            HStack {
                if !model.isBusy {
                    Button("Back", action: back)
                        .buttonStyle(.bordered)
                }
                Spacer()
                if model.canContinue {
                    OnboardingConnectButton(action: next)
                } else {
                    OnboardingFooterActions(model: model)
                }
            }
        }
    }
}
