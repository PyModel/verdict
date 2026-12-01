import SwiftUI
import VerdictCore

struct OnboardingModelStep: View {
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let back: () -> Void
    let next: () -> Void

    @State private var tokenField = ""
    @State private var hasSavedToken = false
    @State private var tokenError: String?
    @State private var showsToken = false

    private let release = ModelRelease.deciderFlash
    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    private var isReady: Bool {
        if case .ready = supervisor.state { downloader.isDownloaded } else { false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                Text("Get the model")
                    .font(.title.bold())
                Text("Verdict answers with \(release.name), a decision model for text and images. It downloads once and runs on this Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ControlCard {
                HStack(spacing: DashboardMetrics.medium) {
                    Image(systemName: "cpu")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(release.name)
                            .font(.headline)
                        Text(downloader.isDownloaded ? "Downloaded" : "\(release.downloadSize.formatted(.byteCount(style: .file))) download")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isReady {
                        Label("Ready", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                .padding(DashboardMetrics.large)
                Divider()
                OnboardingStatusView(phase: downloader.phase, serverState: supervisor.state, isDownloaded: downloader.isDownloaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DashboardMetrics.large)
            }
            .padding(.top, DashboardMetrics.large)

            DisclosureGroup(isExpanded: $showsToken) {
                tokenFields
                    .padding(.top, DashboardMetrics.small)
            } label: {
                HStack {
                    Text("Hugging Face token (optional)")
                    if hasSavedToken {
                        Text("Saved")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.top, DashboardMetrics.large)

            if let tokenError {
                Label(tokenError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .padding(.top, DashboardMetrics.small)
            }

            Spacer(minLength: DashboardMetrics.inset)

            HStack {
                if !downloader.isBusy {
                    Button("Back", action: back)
                }
                Spacer()
                footerActions
            }
        }
        .task {
            do {
                hasSavedToken = try HuggingFaceToken.exists()
            } catch {
                tokenError = error.localizedDescription
            }
        }
        .onChange(of: isReady) { _, ready in
            if ready { next() }
        }
    }

    @ViewBuilder private var footerActions: some View {
        if downloader.isBusy {
            Button("Cancel Download", role: .cancel, action: downloader.cancel)
        } else if downloader.isDownloaded, supervisor.state.isRunning {
            Button("Continue", action: next)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        } else {
            Button(downloader.isDownloaded ? "Start Verdict" : "Download and Start", action: start)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }

    @ViewBuilder private var tokenFields: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if hasSavedToken {
                HStack {
                    Text("A token is saved in your keychain.")
                    Spacer()
                    Button("Remove", role: .destructive, action: removeToken)
                }
            } else {
                SecureField("Access token", text: $tokenField, prompt: Text(verbatim: "hf_…"))
                    .disabled(downloader.isBusy)
            }
            Text("Signed-in downloads get higher rate limits. The token is kept in your keychain and sent only to huggingface.co.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Create a read token", destination: Self.tokensURL)
                .font(.footnote)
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
