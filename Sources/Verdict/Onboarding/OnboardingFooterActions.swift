import SwiftUI
import VerdictApplication

struct OnboardingFooterActions: View {
    let model: ModelOnboardingModel
    let next: () -> Void

    var body: some View {
        if model.isBusy {
            Button("Cancel Download", role: .cancel, action: model.cancelDownload)
        } else if model.canContinue {
            Button("Continue", action: next)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        } else {
            Button(model.primaryActionTitle, action: model.startSelected)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .disabled(!model.canStartSelected)
        }
    }
}
