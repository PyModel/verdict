import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ModelOnboardingModel {
    public enum RowStatus: Hashable, Sendable {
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
    var selectedIsActive: Bool { isInUse(selectedRelease) }
    public var selectedFit: MemoryFit { selectedRelease.memoryFit(forPhysicalMemory: physicalMemoryBytes) }
    var selectedFailure: String? { downloader.phase.failure(for: selectedRelease.id) }

    public var selectedServerState: ServerState {
        selectedIsActive ? supervisor.state : .stopped
    }

    var isSelectedReady: Bool {
        supervisor.state.isReady && selectedIsDownloaded && selectedIsActive
    }

    public var canContinue: Bool {
        isSelectedReady && !isBusy && selectedFailure == nil
    }

    public var waitingForServer: Bool {
        selectedIsActive && supervisor.state.isRunning && !supervisor.state.isReady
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

    public var selectedPhase: ModelDownloader.Phase {
        switch phase {
        case .idle:
            .idle
        case .downloading(let id, _, _), .verifying(let id, _), .finished(let id), .failed(let id, _):
            id == selectedRelease.id ? phase : .idle
        }
    }

    public func acknowledgeStart() {
        pendingStartID = nil
    }

    public var configError: String? {
        supervisor.configError
    }

    public var hasSwitchedToSelection: Bool {
        pendingStartID == selectedRelease.id && selectedIsActive && !downloader.isBusy && selectedPhase.failure(for: selectedRelease.id) == nil
    }

    public var selectedNeedsDownload: Bool {
        !selectedIsDownloaded && selectedRelease.isDownloadable
    }

    public var customModelName: String? {
        let config = supervisor.config
        guard !config.modelPath.isEmpty, downloader.matchingRelease(for: config) == nil else { return nil }
        return config.modelAlias
    }

    public func releases(in statuses: Set<RowStatus>) -> [ModelRelease] {
        releases.filter { statuses.contains(rowStatus(for: $0)) }
    }

    public func folder(for release: ModelRelease) -> URL {
        downloader.folder(for: release)
    }

    public func useLocalFile(at url: URL) throws -> Bool {
        guard !downloader.isBusy else { return false }
        guard let release = try supervisor.useLocalModel(at: url) else { return true }
        selectedRelease = release
        pendingStartID = nil
        downloader.refreshAll(near: url.path(percentEncoded: false))
        if downloader.isDownloaded(release) {
            startSelected()
        }
        return false
    }

    public func rowStatus(for release: ModelRelease) -> RowStatus {
        if downloader.isDownloaded(release) {
            return isInUse(release) ? .inUse : .onDisk
        }
        return release.isDownloadable ? .notDownloaded : .localOnly
    }

    public func prepare(selecting release: ModelRelease?) {
        if !isBusy { pendingStartID = nil }
        loadState()
        if let activeID = downloader.activeReleaseID, let active = downloader.release(withID: activeID) {
            selectedRelease = active
        } else if let release {
            select(release)
        } else if supervisor.needsModel && !selectedIsDownloaded, let installed = releases.first(where: downloader.isDownloaded) {
            select(installed)
        }
    }

    func loadState() {
        downloader.refreshAll(near: supervisor.config.modelPath)
        refreshTokenStatus()
    }

    public func refreshTokenStatus() {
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

    public func startFirstRun() {
        guard !isBusy else { return }
        select(.deciderFlash)
        startSelected()
    }

    public func startSelected() {
        tokenError = nil
        let token: HuggingFaceToken?
        do {
            if tokenField.isEmpty {
                token = selectedIsDownloaded ? nil : try tokenStore.load()
            } else {
                token = try saveToken(tokenField)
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

    @discardableResult
    public func saveToken(_ input: String) throws -> HuggingFaceToken {
        guard let token = HuggingFaceToken(input) else { throw HuggingFaceTokenError.invalidInput }
        try tokenStore.save(token)
        hasSavedToken = true
        tokenError = nil
        tokenField = ""
        return token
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
            supervisor.useModel(release, in: downloader.folder(for: release))
        }
    }

    private func isInUse(_ release: ModelRelease) -> Bool {
        downloader.matches(release, config: supervisor.config)
    }
}
