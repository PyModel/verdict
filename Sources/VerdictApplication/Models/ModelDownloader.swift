import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ModelDownloader {
    public enum Phase: Equatable, Sendable {
        case idle
        case downloading(releaseID: String, received: Int64, total: Int64)
        case verifying(releaseID: String, file: String)
        case finished
        case failed(String)

        public var activeReleaseID: String? {
            switch self {
            case .downloading(let id, _, _), .verifying(let id, _): id
            case .idle, .finished, .failed: nil
            }
        }
    }

    public private(set) var phase: Phase = .idle
    public private(set) var downloadedReleaseIDs: Set<String> = []

    public let storage: any ModelStorage
    public let catalog: any ModelCatalog

    public var root: URL { storage.root }
    public var releases: [ModelRelease] { catalog.releases }
    public var activeReleaseID: String? { phase.activeReleaseID }
    public var isDownloaded: Bool { downloadedReleaseIDs.contains(ModelRelease.deciderFlash.id) }

    public var isBusy: Bool {
        activeReleaseID != nil
    }

    private let transfer: any ArtifactTransfer
    private var job: Task<Void, Never>?

    public init(
        storage: any ModelStorage,
        transfer: any ArtifactTransfer,
        catalog: any ModelCatalog = StaticModelCatalog()
    ) {
        self.storage = storage
        self.transfer = transfer
        self.catalog = catalog
    }

    public func isDownloaded(_ release: ModelRelease) -> Bool {
        downloadedReleaseIDs.contains(release.id)
    }

    public func matches(_ release: ModelRelease, config: ServerConfig) -> Bool {
        storage.matches(release, config: config)
    }

    public func matchingRelease(for config: ServerConfig) -> ModelRelease? {
        catalog.releases.first { storage.matches($0, config: config) }
    }

    public func refresh(_ release: ModelRelease) {
        guard !isBusy else { return }
        if storage.hasExpectedSizes(for: release) {
            downloadedReleaseIDs.insert(release.id)
        } else {
            downloadedReleaseIDs.remove(release.id)
        }
    }

    public func refreshAll() {
        guard !isBusy else { return }
        var present = Set<String>()
        for release in catalog.releases where storage.hasExpectedSizes(for: release) {
            present.insert(release.id)
        }
        downloadedReleaseIDs = present
    }

    public func download(_ release: ModelRelease, token: HuggingFaceToken?, onSuccess: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        phase = .downloading(releaseID: release.id, received: 0, total: release.downloadSize)
        job = Task {
            do {
                try await fetchMissingFiles(of: release, token: token)
                downloadedReleaseIDs.insert(release.id)
                phase = .finished
                onSuccess()
            } catch is CancellationError {
                phase = .idle
            } catch let error as URLError where error.code == .cancelled {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    public func cancel() {
        job?.cancel()
    }

    public func waitForCurrentDownload() async {
        await job?.value
    }

    private func fetchMissingFiles(of release: ModelRelease, token: HuggingFaceToken?) async throws {
        let folder = try storage.prepareFolder(for: release)
        let missing = release.files.filter { !storage.hasExpectedSize(for: $0, of: release) }
        guard !missing.isEmpty else { return }

        let source: HuggingFaceSource
        switch release.distribution {
        case .huggingFace(let hosted):
            source = hosted
        case .localOnly:
            throw ModelDownloadError(message: "\(release.name) is not hosted for download yet. Place its GGUF files in \(folder.path(percentEncoded: false)).")
        }

        try storage.requireFreeSpace(missing.reduce(0) { $0 + $1.size }, for: release)

        var received = release.downloadSize - missing.reduce(0) { $0 + $1.size }
        for file in missing {
            let baseReceived = received
            let total = release.downloadSize
            let releaseID = release.id
            let temporary = try await transfer.download(from: source.downloadURL(for: file), token: token) { [weak self] bytes in
                Task { @MainActor in
                    self?.phase = .downloading(releaseID: releaseID, received: baseReceived + bytes, total: total)
                }
            }
            phase = .verifying(releaseID: release.id, file: file.name)
            try await storage.installVerifiedFile(from: temporary, file: file, of: release)
            received += file.size
        }
    }
}
