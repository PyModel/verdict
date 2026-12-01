import SwiftUI
import VerdictCore

struct OnboardingModelStep: View {
    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let back: () -> Void
    let next: () -> Void

    @State private var selectedRelease: ModelRelease
    @State private var tokenField = ""
    @State private var hasSavedToken = false
    @State private var tokenError: String?
    @State private var showsToken = false
    @State private var startedHere = false

    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    init(supervisor: ServerSupervisor, downloader: ModelDownloader, back: @escaping () -> Void, next: @escaping () -> Void) {
        self.supervisor = supervisor
        self.downloader = downloader
        self.back = back
        self.next = next
        let current = ModelRelease.matching(config: supervisor.config, root: downloader.root)
        _selectedRelease = State(initialValue: current ?? .deciderFlash)
    }

    private var physicalMemory: UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    private var selectedIsDownloaded: Bool {
        downloader.isDownloaded(selectedRelease)
    }

    private var selectedIsActive: Bool {
        selectedRelease.matches(config: supervisor.config, root: downloader.root)
    }

    private var isSelectedReady: Bool {
        if case .ready = supervisor.state { selectedIsDownloaded && selectedIsActive } else { false }
    }

    private var selectedFit: MemoryFit {
        selectedRelease.memoryFit(forPhysicalMemory: physicalMemory)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                Text("Choose a model")
                    .font(.title.bold())
                Text("Verdict runs Perplexity Decider v1.3 locally on your Mac for text and images. Flash fits every Apple silicon Mac; 27B improves accuracy on Macs with 32 GB or more.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ControlCard {
                ForEach(Array(ModelRelease.catalog.enumerated()), id: \.element.id) { index, release in
                    if index > 0 {
                        Divider()
                    }
                    modelOptionRow(for: release)
                }
                Divider()
                OnboardingStatusView(
                    phase: downloader.phase,
                    serverState: selectedIsActive ? supervisor.state : .stopped,
                    isDownloaded: selectedIsDownloaded
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DashboardMetrics.large)
                .padding(.vertical, DashboardMetrics.medium)
            }
            .padding(.top, DashboardMetrics.medium)

            if selectedFit == .insufficient {
                Label(
                    "\(selectedRelease.name) needs at least \(selectedRelease.minimumMemoryLabel) of memory. This Mac has \(physicalMemory.formatted(.byteCount(style: .memory))).",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.callout)
                .foregroundStyle(.orange)
                .padding(.top, DashboardMetrics.small)
            }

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
            .padding(.top, DashboardMetrics.medium)

            if let tokenError {
                Label(tokenError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .padding(.top, DashboardMetrics.small)
            }

            Spacer(minLength: DashboardMetrics.medium)

            HStack {
                if !downloader.isBusy {
                    Button("Back", action: back)
                }
                Spacer()
                footerActions
            }
        }
        .task {
            downloader.refreshAll()
            do {
                hasSavedToken = try HuggingFaceToken.exists()
            } catch {
                tokenError = error.localizedDescription
            }
        }
        .onChange(of: isSelectedReady) { _, ready in
            if ready, startedHere { next() }
        }
    }

    private func modelOptionRow(for release: ModelRelease) -> some View {
        let isSelected = release.id == selectedRelease.id
        let isDownloaded = downloader.isDownloaded(release)
        let isActive = release.matches(config: supervisor.config, root: downloader.root)
        let fit = release.memoryFit(forPhysicalMemory: physicalMemory)
        return Button {
            guard !downloader.isBusy else { return }
            selectedRelease = release
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: DashboardMetrics.small) {
                        Text(release.name)
                            .font(.headline)
                        if fit == .insufficient {
                            Text("\(release.minimumMemoryLabel)+ RAM")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    Text("\(release.summary) · \(release.downloadSize.formatted(.byteCount(style: .file)))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isActive, supervisor.state.isReady {
                    Label("Active", systemImage: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.green)
                } else if isDownloaded {
                    Text("On disk")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if !release.isDownloadable {
                    Text("Local only")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, DashboardMetrics.large)
            .padding(.vertical, DashboardMetrics.medium)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(downloader.isBusy)
    }

    @ViewBuilder private var footerActions: some View {
        if downloader.isBusy {
            Button("Cancel Download", role: .cancel, action: downloader.cancel)
        } else if selectedIsDownloaded, selectedIsActive, supervisor.state.isRunning {
            Button("Continue", action: next)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        } else {
            Button(primaryActionTitle, action: start)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .disabled(!selectedIsDownloaded && !selectedRelease.isDownloadable)
        }
    }

    private var primaryActionTitle: String {
        if selectedIsDownloaded {
            return selectedIsActive ? "Start Verdict" : "Use \(selectedRelease.shortName)"
        }
        return "Download and Start"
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
        startedHere = true
        let token: String?
        do {
            if tokenField.isEmpty {
                token = selectedIsDownloaded ? nil : try HuggingFaceToken.load()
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
        let release = selectedRelease
        let needsSwitch = supervisor.needsModel || !release.matches(config: supervisor.config, root: downloader.root)
        downloader.download(release, token: token) { [supervisor, downloader, release] in
            if needsSwitch {
                supervisor.useModel(release, root: downloader.root, applyRuntimeDefaults: true)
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
