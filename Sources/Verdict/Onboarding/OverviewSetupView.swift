import SwiftUI
import VerdictApplication
import VerdictDomain

struct OverviewSetupView: View {
    static let skippedKey = "overview.skippedSetup"

    let supervisor: ServerSupervisor
    @Bindable var model: ModelOnboardingModel
    let connectAgent: () -> Void
    let skip: () -> Void

    @State private var modelStep: Step?

    enum Step: Int {
        case choose = 1, install

        static func visible(requested: Self?, state: ServerState, busy: Bool, needsModel: Bool) -> Self {
            if busy || state.isRunning { return .install }
            return requested ?? (needsModel ? .choose : .install)
        }
    }

    private var step: Step {
        Step.visible(requested: modelStep, state: supervisor.state, busy: model.isBusy, needsModel: supervisor.needsModel)
    }

    private var usesConfiguredFile: Bool {
        modelStep == nil && !model.isBusy && model.customModelName != nil && !supervisor.needsModel
    }

    private var canConnect: Bool {
        usesConfiguredFile ? supervisor.state.isReady : model.canContinue
    }

    private var title: String {
        switch step {
        case .choose: "Choose a model"
        case .install: canConnect ? "Connect your coding agent" : "Start your model"
        }
    }

    private var instructions: String {
        if step == .choose {
            return "Verdict runs on your Mac. Start with Flash, or choose Decider 27B or Clef 2 if you already have their files."
        }
        if canConnect { return "Choose your coding agent on the next screen for connection instructions." }
        if model.isBusy || model.waitingForServer || (usesConfiguredFile && supervisor.state.isRunning) {
            return "Stay here to follow setup. You can connect your agent when the model is ready."
        }
        if usesConfiguredFile || model.selectedIsDownloaded {
            return "Start Verdict with the files already on this Mac. No download is needed."
        }
        if model.selectedNeedsDownload {
            return "Select Download and Start to get Flash from Hugging Face and run it on this Mac."
        }
        return "Add the model and projector files to the folder below, then select Check for Files."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                HStack {
                    Text("Step \(step.rawValue) of 2")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Skip setup", action: skip)
                        .help("Hide this guide without changing downloads or usage history")
                }
                Text(title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(instructions)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            switch step {
            case .choose:
                ControlCard {
                    ForEach(model.releases) { release in
                        if release != model.releases.first { Divider() }
                        OnboardingModelRow(release: release, model: model)
                    }
                }
                HStack(spacing: DashboardMetrics.medium) {
                    Text("Nothing downloads in this step.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Continue") { modelStep = .install }
                        .keyboardShortcut(.defaultAction)
                }
            case .install:
                install
            }
        }
        .onboardingActions()
        .frame(maxWidth: 820, alignment: .leading)
        .frame(maxWidth: .infinity)
        .onAppear { model.prepare(selecting: nil) }
    }

    @ViewBuilder
    private var install: some View {
        ControlCard {
            VStack(alignment: .leading, spacing: DashboardMetrics.small) {
                if usesConfiguredFile {
                    Text(supervisor.config.modelAlias).font(.headline)
                    OnboardingStatusView(phase: .idle, serverState: supervisor.state, isDownloaded: true)
                } else {
                    ModelReleaseSummary(release: model.selectedRelease, physicalMemory: model.physicalMemoryBytes)
                    if model.selectedIsDownloaded {
                        let folder = model.folder(for: model.selectedRelease).path(percentEncoded: false)
                        Label((folder as NSString).abbreviatingWithTildeInPath, systemImage: "folder")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    OnboardingStatusView(phase: model.selectedPhase, serverState: model.selectedServerState, isDownloaded: model.selectedIsDownloaded)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DashboardMetrics.large)
            if !usesConfiguredFile && model.rowStatus(for: model.selectedRelease) == .localOnly {
                PlaceFilesHint(folder: model.folder(for: model.selectedRelease))
            }
        }
        if model.selectedNeedsDownload && !model.isBusy && !usesConfiguredFile {
            OnboardingTokenSection(model: model)
        }
        if let error = model.tokenError ?? model.configError {
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        }
        if canConnect {
            OnboardingConnectButton(action: connectAgent)
                .frame(maxWidth: .infinity, alignment: .center)
        } else {
            HStack {
                if !model.isBusy && !supervisor.state.isRunning {
                    Button("Back") { modelStep = .choose }
                }
                Spacer()
                if usesConfiguredFile {
                    Button("Start Verdict", action: supervisor.start)
                        .disabled(supervisor.state.isRunning)
                } else if !model.canStartSelected {
                    Button("Check for Files") { model.prepare(selecting: model.selectedRelease) }
                } else {
                    OnboardingFooterActions(model: model)
                }
            }
        }
    }
}
