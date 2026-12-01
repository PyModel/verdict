import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ModelOnboardingModel {
    public var selectedRelease: ModelRelease
    public var tokenField = ""
    public private(set) var hasSavedToken = false
    public private(set) var tokenError: String?
    public var showsToken = false
    public private(set) var startedHere = false

    public let supervisor: ServerSupervisor
    public let downloader: ModelDownloader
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

    public var releases: [ModelRelease] {
        downloader.releases
    }

    public var physicalMemoryBytes: UInt64 {
        system.physicalMemoryBytes
    }

    public var selectedIsDownloaded: Bool {
        downloader.isDownloaded(selectedRelease)
    }

    public var selectedIsActive: Bool {
        downloader.matches(selectedRelease, config: supervisor.config)
    }

    public var isSelectedReady: Bool {
        supervisor.state.isReady && selectedIsDownloaded && selectedIsActive
    }

    public var selectedFit: MemoryFit {
        selectedRelease.memoryFit(forPhysicalMemory: physicalMemoryBytes)
    }

    public var primaryActionTitle: String {
        if selectedIsDownloaded {
            return selectedIsActive ? "Start Verdict" : "Use \(selectedRelease.shortName)"
        }
        return "Download and Start"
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
        guard !downloader.isBusy else { return }
        selectedRelease = release
    }

    public func startSelected() {
        tokenError = nil
        startedHere = true
        let token: String?
        do {
            if tokenField.isEmpty {
                token = selectedIsDownloaded ? nil : try tokenStore.load()
            } else {
                guard let valid = HuggingFaceTokenPolicy.validated(tokenField) else {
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
        let needsSwitch = supervisor.needsModel || !downloader.matches(release, config: supervisor.config)
        downloader.download(release, token: token) { [supervisor, release] in
            if needsSwitch {
                supervisor.useModel(release, applyRuntimeDefaults: true)
            } else {
                supervisor.start()
            }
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
}
