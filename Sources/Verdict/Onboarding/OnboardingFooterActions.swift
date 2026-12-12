import SwiftUI
import VerdictApplication

extension View {
    func onboardingActions() -> some View {
        buttonStyle(.borderedProminent)
            .controlSize(.large)
    }
}

struct OnboardingConnectButton: View {
    static let openedKey = "overview.didOpenAgentSetup"
    @AppStorage(OnboardingConnectButton.openedKey) private var openedAgentSetup = false
    let action: () -> Void

    var body: some View {
        Button("Connect to Agent") {
            openedAgentSetup = true
            action()
        }
        .keyboardShortcut(.defaultAction)
    }
}

struct CheckModelFilesButton: View {
    let model: ModelOnboardingModel
    @State private var missing: [String] = []

    var body: some View {
        Button("Check for Files") {
            missing = model.checkForFiles().map(\.name)
        }
        .alert("Missing or incomplete files", isPresented: Binding(
            get: { !missing.isEmpty },
            set: { if !$0 { missing = [] } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(missing.joined(separator: "\n"))
        }
    }
}

struct CancelModelSetupButton: View {
    let model: ModelOnboardingModel

    var body: some View {
        Button(title, role: .cancel, action: model.cancelDownload)
            .buttonStyle(.bordered)
    }

    private var title: String {
        if case .verifying = model.selectedPhase { return "Cancel Verification" }
        return "Cancel Download"
    }
}

struct OnboardingFooterActions: View {
    let model: ModelOnboardingModel

    var body: some View {
        if model.isBusy {
            CancelModelSetupButton(model: model)
        } else if !model.canStartSelected {
            CheckModelFilesButton(model: model)
                .keyboardShortcut(.defaultAction)
        } else if model.waitingForServer {
            ProgressView().controlSize(.small)
            Text("Starting Verdict…").foregroundStyle(.secondary)
        } else {
            if model.selectedNeedsDownload {
                CheckModelFilesButton(model: model)
                    .buttonStyle(.bordered)
            }
            Button(model.primaryActionTitle, action: model.startSelected)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }
}
