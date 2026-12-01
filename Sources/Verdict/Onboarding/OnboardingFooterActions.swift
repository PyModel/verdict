import SwiftUI
import VerdictApplication

struct OnboardingFooterActions: View {
    let model: ModelOnboardingModel
    let next: () -> Void

    var body: some View {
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
}
