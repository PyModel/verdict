import SwiftUI
import VerdictCore

/// First-run window: downloads Decider Flash v1.3, optionally with a Hugging Face token, then starts the server.
struct OnboardingView: View {
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let close: () -> Void

    @State private var tokenField = ""
    @State private var hasSavedToken = HuggingFaceToken.load() != nil
    @State private var tokenError: String?
    @State private var isDownloaded = ModelRelease.deciderFlash.isDownloaded(in: ModelRelease.modelsRoot)

    private let release = ModelRelease.deciderFlash
    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()
            Form {
                Section("Model") {
                    LabeledContent(release.name) {
                        Text(isDownloaded ? "Downloaded" : release.downloadSize.formatted(.byteCount(style: .file)))
                            .foregroundStyle(.secondary)
                    }
                    Text("A decision model for yes/no, choice and score questions over text and images. It runs on this Mac, and nothing is sent elsewhere.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                tokenSection
                Section("Status") {
                    StatusView(phase: downloader.phase, serverState: supervisor.state, isDownloaded: isDownloaded)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                if downloader.isBusy {
                    Button("Cancel Download", role: .cancel, action: downloader.cancel)
                } else {
                    Button("Close", action: close)
                        .keyboardShortcut(.cancelAction)
                    Button(isDownloaded ? "Start Verdict" : "Download and Start", action: start)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding()
        }
        .frame(width: 520)
    }

    private var tokenSection: some View {
        Section {
            if hasSavedToken {
                LabeledContent("Access token") {
                    Button("Remove", role: .destructive, action: removeToken)
                }
            } else {
                SecureField("Access token", text: $tokenField, prompt: Text(verbatim: "hf_…"))
                    .disabled(downloader.isBusy)
            }
            if let tokenError {
                Text(tokenError)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Hugging Face token (optional)")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Signed-in downloads get higher rate limits. The token is kept in your keychain and sent only to huggingface.co.")
                Link("Create a read token", destination: Self.tokensURL)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private func start() {
        tokenError = nil
        var token = HuggingFaceToken.load()
        if !tokenField.isEmpty {
            guard let valid = HuggingFaceToken.validated(tokenField) else {
                tokenError = "That does not look like a Hugging Face token. Tokens start with hf_."
                return
            }
            do {
                try HuggingFaceToken.save(valid)
                tokenField = ""
                hasSavedToken = true
                token = valid
            } catch {
                tokenError = error.localizedDescription
                return
            }
        }
        downloader.download(release, token: token) { [supervisor, release] in
            isDownloaded = true
            supervisor.useModel(release)
        }
    }

    private func removeToken() {
        do {
            try HuggingFaceToken.delete()
            hasSavedToken = false
            tokenError = nil
        } catch {
            tokenError = error.localizedDescription
        }
    }
}

private struct OnboardingHeader: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Welcome to Verdict")
                .font(.title2.bold())
            Text("Verdict serves a local decision model to your apps and agents.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 24)
        .padding(.horizontal)
    }
}

private struct StatusView: View {
    let phase: ModelDownloader.Phase
    let serverState: ServerState
    let isDownloaded: Bool

    var body: some View {
        switch phase {
        case .downloading(let received, let total):
            VStack(alignment: .leading) {
                ProgressView(value: Double(received), total: Double(max(total, 1)))
                Text("\(received.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        case .verifying(let file):
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking \(file)…")
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        case .finished, .idle:
            Text(isDownloaded ? serverState.summary : "Not downloaded yet")
                .foregroundStyle(.secondary)
        }
    }
}
