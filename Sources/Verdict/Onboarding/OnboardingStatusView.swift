import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingStatusView: View {
    let phase: ModelDownloader.Phase
    let serverState: ServerState
    let status: ModelOnboardingModel.RowStatus

    init(model: ModelOnboardingModel) {
        phase = model.selectedPhase
        serverState = model.selectedServerState
        status = model.rowStatus(for: model.selectedRelease)
    }

    init(configuredFile state: ServerState) {
        phase = .idle
        serverState = state
        status = .inUse
    }

    private var statusText: String {
        switch status {
        case .inUse: serverState.summary
        case .onDisk: "Files found"
        case .localOnly: "Local files required"
        case .notDownloaded: "Not downloaded yet"
        }
    }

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
            if status == .inUse && serverState.isReady {
                Label("Model started successfully", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Text(statusText)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
