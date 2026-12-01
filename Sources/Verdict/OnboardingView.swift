import SwiftUI
import VerdictCore

struct OnboardingView: View {
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let close: () -> Void

    @State private var tokenField = ""
    @State private var hasSavedToken = false
    @State private var tokenError: String?

    private let release = ModelRelease.deciderFlash
    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()
            Form {
                Section("Model") {
                    LabeledContent(release.name) {
                        Text(downloader.isDownloaded ? "Downloaded" : release.downloadSize.formatted(.byteCount(style: .file)))
                            .foregroundStyle(.secondary)
                    }
                    Text("A decision model for yes/no, choice and score questions over text and images. It runs on this Mac, and nothing is sent elsewhere.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                tokenSection
                Section("Status") {
                    OnboardingStatusView(phase: downloader.phase, serverState: supervisor.state, isDownloaded: downloader.isDownloaded)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                if downloader.isBusy {
                    Button("Cancel Download", role: .cancel, action: downloader.cancel)
                } else if downloader.isDownloaded, supervisor.state.isRunning {
                    Button("Done", action: close)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Close", action: close)
                        .keyboardShortcut(.cancelAction)
                    Button(downloader.isDownloaded ? "Start Verdict" : "Download and Start", action: start)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding()
        }
        .frame(width: 520)
        .task {
            do {
                hasSavedToken = try HuggingFaceToken.exists()
            } catch {
                tokenError = error.localizedDescription
            }
        }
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
                    .foregroundStyle(.secondary)
                Link("Create a read token", destination: Self.tokensURL)
            }
            .font(.footnote)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func start() {
        tokenError = nil
        let token: String?
        do {
            if tokenField.isEmpty {
                token = downloader.isDownloaded ? nil : try HuggingFaceToken.load()
            } else {
                guard let valid = HuggingFaceToken.validated(tokenField) else {
                    tokenError = "That does not look like a Hugging Face token. Tokens start with hf_."
                    return
                }
                try HuggingFaceToken.save(valid)
                tokenField = ""
                hasSavedToken = true
                token = valid
            }
        } catch {
            tokenError = error.localizedDescription
            return
        }
        let configHadNoModel = supervisor.needsModel
        downloader.download(release, token: token) { [supervisor, downloader, release] in
            if configHadNoModel {
                supervisor.useModel(release, root: downloader.root)
            } else {
                supervisor.start()
            }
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
