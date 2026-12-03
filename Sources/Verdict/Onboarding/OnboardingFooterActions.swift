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

struct OnboardingFooterActions: View {
    let model: ModelOnboardingModel

    var body: some View {
        if model.isBusy {
            Button("Cancel Download", role: .cancel, action: model.cancelDownload)
        } else if model.waitingForServer {
            ProgressView().controlSize(.small)
            Text("Starting Verdict…").foregroundStyle(.secondary)
        } else {
            Button(model.primaryActionTitle, action: model.startSelected)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .disabled(!model.canStartSelected)
        }
    }
}
