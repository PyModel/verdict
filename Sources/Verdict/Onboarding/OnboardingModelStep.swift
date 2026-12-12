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
                Text("Download Decider Flash or use local files for Decider 27B or Cloudflare Clef 2. All models process text and images on your Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ControlCard {
                        ForEach(model.releases) { release in
                            if release.id != model.releases.first?.id {
                                Divider()
                            }
                            OnboardingModelRow(release: release, model: model)
                            if model.rowStatus(for: release) == .localOnly, release.id == model.selectedRelease.id {
                                PlaceFilesHint(folder: model.folder(for: release))
                            }
                        }
                        Divider()
                        OnboardingStatusView(
                            phase: model.selectedPhase,
                            serverState: model.selectedServerState,
                            isDownloaded: model.selectedIsDownloaded
                        )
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

                    if model.selectedNeedsDownload {
                        OnboardingTokenSection(model: model)
                            .padding(.top, DashboardMetrics.medium)
                    }

                    if let tokenError = model.tokenError ?? model.configError {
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
                }
                Spacer()
                if model.canContinue {
                    OnboardingConnectButton(action: next)
                } else if !model.canStartSelected {
                    Button("Check for Files") { model.prepare(selecting: model.selectedRelease) }
                } else {
                    OnboardingFooterActions(model: model)
                }
            }
        }
    }
}
