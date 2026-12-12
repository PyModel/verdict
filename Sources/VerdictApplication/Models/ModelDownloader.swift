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
        case finished(releaseID: String)
        case failed(releaseID: String, message: String)

        var activeReleaseID: String? {
            switch self {
            case .downloading(let id, _, _), .verifying(let id, _): id
            case .idle, .finished, .failed: nil
            }
        }

        public func failure(for releaseID: String) -> String? {
            if case .failed(releaseID, let message) = self { message } else { nil }
        }
    }

    public private(set) var phase: Phase = .idle
    private(set) var downloadedReleaseIDs: Set<String> = []

    public let releases: [ModelRelease]

    var activeReleaseID: String? { phase.activeReleaseID }

    public var isBusy: Bool {
        activeReleaseID != nil
    }

    private var storage: any ModelStorage
    private let transfer: any ArtifactTransfer
    private var job: Task<Void, Never>?
    private var jobID: UUID?

    public init(storage: any ModelStorage, transfer: any ArtifactTransfer, releases: [ModelRelease] = ModelRelease.catalog) {
        self.storage = storage
        self.transfer = transfer
        self.releases = releases
    }

    public func isDownloaded(_ release: ModelRelease) -> Bool {
        downloadedReleaseIDs.contains(release.id)
    }

    public func matches(_ release: ModelRelease, config: ServerConfig) -> Bool {
        storage.matches(release, config: config)
    }

    func matchingRelease(for config: ServerConfig) -> ModelRelease? {
        releases.first { storage.matches($0, config: config) }
    }

    public func folder(for release: ModelRelease) -> URL {
        storage.folder(for: release)
    }

    public func release(withID id: String) -> ModelRelease? {
        releases.first { $0.id == id }
    }

    public func refreshAll(near configuredModelPath: String? = nil) {
        guard !isBusy else { return }
        storage = storage.resolvingInstallations(for: releases, near: configuredModelPath)
        downloadedReleaseIDs = Set(releases.filter(storage.hasExpectedSizes).map(\.id))
    }

    public func download(_ release: ModelRelease, token: HuggingFaceToken?, onSuccess: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        let useLocalFiles = isDownloaded(release)
        let id = UUID()
        jobID = id
        phase = useLocalFiles
            ? .verifying(releaseID: release.id, file: release.model.name)
            : .downloading(releaseID: release.id, received: 0, total: release.downloadSize)
        job = Task {
            do {
                if useLocalFiles {
                    guard storage.hasExpectedSizes(for: release) else {
                        downloadedReleaseIDs.remove(release.id)
                        throw ModelDownloadError(message: "The model files changed. Check the folder before continuing.")
                    }
                    try await verifyUnstampedFiles(of: release)
                } else {
                    try await installMissingFiles(of: release, token: token, job: id)
                }
                try Task.checkCancellation()
                guard jobID == id else { return }
                downloadedReleaseIDs.insert(release.id)
                phase = .finished(releaseID: release.id)
                onSuccess()
            } catch is CancellationError {
                guard jobID == id else { return }
                phase = .idle
            } catch {
                guard jobID == id else { return }
                phase = .failed(releaseID: release.id, message: error.localizedDescription)
            }
        }
    }

    public func cancel() {
        job?.cancel()
    }

    func waitForCurrentDownload() async {
        await job?.value
    }

    func checkForFiles(of release: ModelRelease, near modelPath: String) -> [ModelFile] {
        refreshAll(near: modelPath)
        let missing = missingFiles(for: release)
        if missing.isEmpty, phase.failure(for: release.id) != nil {
            phase = .idle
        }
        return missing
    }

    private func missingFiles(for release: ModelRelease) -> [ModelFile] {
        release.files.filter { !storage.hasExpectedSize(for: $0, of: release) }
    }

    private func installMissingFiles(of release: ModelRelease, token: HuggingFaceToken?, job: UUID) async throws {
        let folder = try storage.prepareFolder(for: release)
        let missing = missingFiles(for: release)

        guard let source = release.distribution.hostedSource else {
            guard missing.isEmpty else {
                throw ModelDownloadError(message: "\(release.name) is not hosted for download yet. Place its GGUF files in \(folder.path(percentEncoded: false)).")
            }
            try await verifyUnstampedFiles(of: release)
            return
        }

        guard !missing.isEmpty else {
            try await verifyUnstampedFiles(of: release)
            return
        }
        try storage.requireFreeSpace(missing.reduce(0) { $0 + $1.size }, for: release)

        var received = release.downloadSize - missing.reduce(0) { $0 + $1.size }
        for file in missing {
            let baseReceived = received
            let total = release.downloadSize
            let releaseID = release.id
            let temporary = try await transfer.download(from: try source.downloadURL(for: file), token: token) { [weak self] bytes in
                Task { @MainActor in
                    self?.applyProgress(job: job, releaseID: releaseID, received: baseReceived + bytes, total: total)
                }
            }
            phase = .verifying(releaseID: release.id, file: file.name)
            try await storage.installVerifiedFile(from: temporary, file: file, of: release)
            received += file.size
            phase = .downloading(releaseID: release.id, received: received, total: total)
        }
        try await verifyUnstampedFiles(of: release)
    }

    private func verifyUnstampedFiles(of release: ModelRelease) async throws {
        for file in release.files where !storage.isVerified(file, of: release) {
            try Task.checkCancellation()
            phase = .verifying(releaseID: release.id, file: file.name)
            try await storage.verifyInstalledFile(file, of: release)
        }
    }

    private func applyProgress(job: UUID, releaseID: String, received: Int64, total: Int64) {
        guard jobID == job, case .downloading(releaseID, let current, _) = phase, received >= current else { return }
        phase = .downloading(releaseID: releaseID, received: received, total: total)
    }
}
