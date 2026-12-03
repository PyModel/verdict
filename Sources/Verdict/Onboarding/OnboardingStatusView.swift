import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingStatusView: View {
    let phase: ModelDownloader.Phase
    let serverState: ServerState
    let isDownloaded: Bool

    var body: some View {
        switch phase {
        case .downloading(_, let received, let total):
            VStack(alignment: .leading) {
                ProgressView(value: Double(received), total: Double(max(total, 1)))
                    .accessibilityLabel("Model download")
                Text("\(received.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        case .verifying(_, let file):
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking \(file)…")
            }
        case .failed(_, let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        case .finished, .idle:
            if isDownloaded && serverState.isReady {
                Label("Model started successfully", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Text(isDownloaded ? serverState.summary : "Not downloaded yet")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
