import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingModelStep: View {
    @Bindable var model: ModelOnboardingModel
    let back: () -> Void
    let next: () -> Void

    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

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
                ForEach(Array(model.releases.enumerated()), id: \.element.id) { index, release in
                    if index > 0 {
                        Divider()
                    }
                    modelOptionRow(for: release)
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
                tokenFields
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
                footerActions
            }
        }
        .task {
            model.loadState()
        }
        .onChange(of: model.isSelectedReady) { _, ready in
            if ready, model.startedHere { next() }
        }
    }

    private func modelOptionRow(for release: ModelRelease) -> some View {
        let isSelected = release.id == model.selectedRelease.id
        let isDownloaded = model.downloader.isDownloaded(release)
        let isActive = model.downloader.matches(release, config: model.supervisor.config)
        let fit = release.memoryFit(forPhysicalMemory: model.physicalMemoryBytes)
        return Button {
            model.select(release)
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.downloader.isBusy)
    }

    @ViewBuilder private var footerActions: some View {
        if model.downloader.isBusy {
            Button("Cancel Download", role: .cancel, action: model.downloader.cancel)
        } else if model.selectedIsDownloaded, model.selectedIsActive, model.supervisor.state.isRunning {
            Button("Continue", action: next)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        } else {
            Button(model.primaryActionTitle, action: model.startSelected)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .disabled(!model.selectedIsDownloaded && !model.selectedRelease.isDownloadable)
        }
    }

    @ViewBuilder private var tokenFields: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if model.hasSavedToken {
                HStack {
                    Text("A token is saved in your keychain.")
                    Spacer()
                    Button("Remove", role: .destructive, action: model.removeToken)
                }
            } else {
                SecureField("Access token", text: $model.tokenField, prompt: Text(verbatim: "hf_…"))
                    .disabled(model.downloader.isBusy)
            }
            Text("Signed-in downloads get higher rate limits. The token is kept in your keychain and sent only to huggingface.co.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Create a read token", destination: Self.tokensURL)
                .font(.footnote)
        }
    }
}
