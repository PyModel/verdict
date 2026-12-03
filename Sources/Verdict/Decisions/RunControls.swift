import SwiftUI
import VerdictDomain

struct RunControls: View {
    let mode: VerificationMode
    let serverReady: Bool
    let canRun: Bool
    let blockedReason: String?
    let isRunning: Bool
    let start: () -> Void
    let cancel: () -> Void

    private var hint: LocalizedStringKey {
        if isRunning { return "Asking the model…" }
        if !serverReady { return "Waiting for the server" }
        if let blockedReason { return "\(blockedReason)" }
        if !canRun { return "Fill in every required field" }
        return "⌘↩ to run"
    }

    var body: some View {
        HStack(spacing: DashboardMetrics.small) {
            if isRunning {
                ProgressView()
                    .controlSize(.small)
            }
            Text(hint)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            if isRunning {
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
            }
            Button("Run \(mode.title)", systemImage: "play.fill", action: start)
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!serverReady || !canRun || isRunning)
                .help("Send this request to the local server (⌘↩)")
        }
    }
}
