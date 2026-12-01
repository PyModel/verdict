import SwiftUI
import VerdictCore

struct RunControls: View {
    let mode: VerificationMode
    let serverReady: Bool
    let canRun: Bool
    let isRunning: Bool
    let start: () -> Void
    let cancel: () -> Void

    private var hint: LocalizedStringKey? {
        if !serverReady { return "Waiting for the server" }
        if !canRun { return "Fill in every required field" }
        return nil
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: DashboardMetrics.small) {
            HStack(spacing: DashboardMetrics.small) {
                if isRunning {
                    ProgressView()
                        .controlSize(.small)
                    Button("Cancel", action: cancel)
                        .keyboardShortcut(.cancelAction)
                }
                Button("Run \(mode.title)", systemImage: "play.fill", action: start)
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!serverReady || !canRun || isRunning)
                    .help("Send this request to the local server (⌘↩)")
            }
            if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
