import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ModelOnboardingModel {
    public enum RowStatus: Equatable, Sendable {
        case inUse
        case onDisk
        case localOnly
        case notDownloaded
    }

    public private(set) var selectedRelease: ModelRelease
    public var tokenField = ""
    public private(set) var hasSavedToken = false
    public private(set) var tokenError: String?
    public var showsToken = false
    private var pendingStartID: String?

    private let supervisor: ServerSupervisor
    private let downloader: ModelDownloader
    private let tokenStore: any TokenStore
    private let system: any SystemEnvironment

    public init(
        supervisor: ServerSupervisor,
        downloader: ModelDownloader,
        tokenStore: any TokenStore,
        system: any SystemEnvironment
    ) {
        self.supervisor = supervisor
        self.downloader = downloader
        self.tokenStore = tokenStore
        self.system = system
        self.selectedRelease = downloader.matchingRelease(for: supervisor.config) ?? downloader.releases.first ?? .deciderFlash
    }

    public var releases: [ModelRelease] { downloader.releases }
    public var physicalMemoryBytes: UInt64 { system.physicalMemoryBytes }
    public var phase: ModelDownloader.Phase { downloader.phase }
    public var isBusy: Bool { downloader.isBusy }
    public var selectedIsDownloaded: Bool { downloader.isDownloaded(selectedRelease) }
    public var selectedIsActive: Bool { isInUse(selectedRelease) }
    public var selectedFit: MemoryFit { selectedRelease.memoryFit(forPhysicalMemory: physicalMemoryBytes) }
    public var selectedFailure: String? { downloader.phase.failure(for: selectedRelease.id) }

    public var selectedServerState: ServerState {
        selectedIsActive ? supervisor.state : .stopped
    }

    public var isSelectedReady: Bool {
        supervisor.state.isReady && selectedIsDownloaded && selectedIsActive
    }

    public var canContinue: Bool {
        selectedIsDownloaded && selectedIsActive && supervisor.state.isRunning
    }

    public var shouldAdvance: Bool {
        pendingStartID == selectedRelease.id && isSelectedReady
    }

    public var canStartSelected: Bool {
        selectedIsDownloaded || selectedRelease.isDownloadable
    }

    public var primaryActionTitle: String {
        if selectedIsDownloaded {
            return selectedIsActive ? "Start Verdict" : "Use \(selectedRelease.shortName)"
        }
        return "Download and Start"
    }

    public func rowStatus(for release: ModelRelease) -> RowStatus {
        if isInUse(release) { return .inUse }
        if downloader.isDownloaded(release) { return .onDisk }
        return release.isDownloadable ? .notDownloaded : .localOnly
    }

    public func prepare(selecting release: ModelRelease?) {
        loadState()
        if let activeID = downloader.activeReleaseID, let active = downloader.release(withID: activeID) {
            selectedRelease = active
        } else if let release {
            select(release)
        }
    }

    public func loadState() {
        downloader.refreshAll()
        do {
            hasSavedToken = try tokenStore.exists()
            tokenError = nil
        } catch {
            tokenError = error.localizedDescription
        }
    }

    public func select(_ release: ModelRelease) {
        guard !downloader.isBusy, release.id != selectedRelease.id else { return }
        selectedRelease = release
        pendingStartID = nil
    }

    public func cancelDownload() {
        downloader.cancel()
    }

    public func startSelected() {
        tokenError = nil
        let token: HuggingFaceToken?
        do {
            if tokenField.isEmpty {
                token = selectedIsDownloaded ? nil : try tokenStore.load()
            } else {
                guard let valid = HuggingFaceToken(tokenField) else {
                    tokenError = "That does not look like a Hugging Face token. Tokens start with hf_."
                    return
                }
                try tokenStore.save(valid)
                tokenField = ""
                hasSavedToken = true
                token = valid
            }
        } catch {
            tokenError = error.localizedDescription
            return
        }

        let release = selectedRelease
        pendingStartID = release.id
        downloader.download(release, token: token) { [weak self] in
            self?.activate(release)
        }
    }

    public func removeToken() {
        do {
            try tokenStore.delete()
            hasSavedToken = false
            tokenError = nil
        } catch {
            tokenError = error.localizedDescription
        }
    }

    private func activate(_ release: ModelRelease) {
        if isInUse(release) && !supervisor.needsModel {
            supervisor.start()
        } else {
            supervisor.useModel(release)
        }
    }

    private func isInUse(_ release: ModelRelease) -> Bool {
        downloader.matches(release, config: supervisor.config)
    }
}
