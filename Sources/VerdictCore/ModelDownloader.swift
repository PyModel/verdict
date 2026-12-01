import CryptoKit
import Foundation
import Observation
import os

@MainActor
@Observable
public final class ModelDownloader {
    public enum Phase: Equatable, Sendable {
        case idle
        case downloading(received: Int64, total: Int64)
        case verifying(file: String)
        case finished
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var isDownloaded = false
    public private(set) var downloadedReleaseIDs: Set<String> = []
    public private(set) var activeReleaseID: String?
    public let root: URL

    public var isBusy: Bool {
        switch phase {
        case .downloading, .verifying: true
        case .idle, .finished, .failed: false
        }
    }

    nonisolated static let stallTimeout: TimeInterval = 60
    nonisolated static let maxDownloadTime: TimeInterval = 12 * 60 * 60
    nonisolated static let spareBytes: Int64 = 1_000_000_000

    private let session: URLSession
    private var job: Task<Void, Never>?

    public init(root: URL = ModelRelease.modelsRoot) {
        self.root = root
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = Self.stallTimeout
        configuration.timeoutIntervalForResource = Self.maxDownloadTime
        session = URLSession(configuration: configuration)
    }

    public func isDownloaded(_ release: ModelRelease) -> Bool {
        downloadedReleaseIDs.contains(release.id)
    }

    public func refresh(_ release: ModelRelease) {
        guard !isBusy else { return }
        let present = release.hasExpectedSizes(in: root)
        isDownloaded = present
        if present {
            downloadedReleaseIDs.insert(release.id)
        } else {
            downloadedReleaseIDs.remove(release.id)
        }
    }

    public func refreshAll(_ releases: [ModelRelease] = ModelRelease.catalog) {
        guard !isBusy else { return }
        var present = Set<String>()
        for release in releases where release.hasExpectedSizes(in: root) {
            present.insert(release.id)
        }
        downloadedReleaseIDs = present
        isDownloaded = present.contains(ModelRelease.deciderFlash.id)
    }

    public func download(_ release: ModelRelease, token: String?, onSuccess: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        activeReleaseID = release.id
        phase = .downloading(received: 0, total: release.downloadSize)
        job = Task {
            defer { activeReleaseID = nil }
            do {
                try await fetchMissingFiles(of: release, token: token)
                isDownloaded = true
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

    private func fetchMissingFiles(of release: ModelRelease, token: String?) async throws {
        let folder = release.folder(in: root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let missing = release.files.filter { !ModelRelease.hasExpectedSize(release.location(of: $0, in: root), $0) }
        if !missing.isEmpty, !release.isDownloadable {
            throw DownloadError(message: "\(release.name) is not hosted for download yet. Place its GGUF files in \(folder.path(percentEncoded: false)).")
        }
        try Self.requireFreeSpace(missing.reduce(0) { $0 + $1.size }, at: folder)

        var received = release.downloadSize - missing.reduce(0) { $0 + $1.size }
        for file in missing {
            try await fetch(file, of: release, token: token, alreadyReceived: received)
            received += file.size
        }
    }

    private func fetch(_ file: ModelFile, of release: ModelRelease, token: String?, alreadyReceived: Int64) async throws {
        let destination = release.location(of: file, in: root)
        let partial = destination.appendingPathExtension("part")
        let delegate = DownloadDelegate()

        let progress = Task { [weak self] in
            while !Task.isCancelled {
                if let task = delegate.task {
                    self?.phase = .downloading(received: alreadyReceived + task.countOfBytesReceived, total: release.downloadSize)
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { progress.cancel() }

        let request = Self.request(for: release.downloadURL(for: file), token: token)
        let (temporary, response) = try await session.download(for: request, delegate: delegate)
        progress.cancel()
        defer { try? FileManager.default.removeItem(at: temporary) }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw DownloadError(message: Self.failureMessage(status: status)) }

        try? FileManager.default.removeItem(at: partial)
        try FileManager.default.moveItem(at: temporary, to: partial)
        phase = .verifying(file: file.name)
        do {
            guard ModelRelease.hasExpectedSize(partial, file) else {
                throw DownloadError(message: "\(file.name) has the wrong size. Try again.")
            }
            guard try await Self.sha256(of: partial) == file.sha256 else {
                throw DownloadError(message: "\(file.name) failed its checksum. Try again.")
            }
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
        try Self.replaceAtomically(destination, with: partial, named: file.name)
    }

    nonisolated static func replaceAtomically(_ destination: URL, with verified: URL, named name: String) throws {
        guard rename(verified.path(percentEncoded: false), destination.path(percentEncoded: false)) == 0 else {
            throw DownloadError(message: "Could not move \(name) into place (errno \(errno)).")
        }
    }

    nonisolated static func request(for url: URL, token: String?) -> URLRequest {
        var request = URLRequest(url: url)
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    nonisolated static func failureMessage(status: Int) -> String {
        switch status {
        case 401, 403: "Hugging Face refused the download (HTTP \(status)). Check the access token."
        case 404: "The model file was not found on Hugging Face (HTTP 404)."
        case 429: "Hugging Face rate limit reached. Add an access token or try again later."
        default: "The download failed (HTTP \(status))."
        }
    }

    nonisolated static func requireFreeSpace(_ bytes: Int64, at folder: URL) throws {
        guard bytes > 0 else { return }
        let values = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let needed = bytes + spareBytes
        if let available = values.volumeAvailableCapacityForImportantUsage, available < needed {
            let format = ByteCountFormatStyle(style: .file)
            throw DownloadError(message: "Not enough disk space: \(format.format(needed)) needed, \(format.format(available)) free.")
        }
    }

    @concurrent
    nonisolated static func sha256(of url: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

struct DownloadError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class DownloadDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let current = OSAllocatedUnfairLock<URLSessionTask?>(initialState: nil)

    var task: URLSessionTask? { current.withLock { $0 } }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        current.withLock { $0 = task }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        Self.keepingTokenOnlyOnHuggingFace(request)
    }

    static func keepingTokenOnlyOnHuggingFace(_ request: URLRequest) -> URLRequest {
        guard request.url?.scheme != "https" || request.url?.host() != "huggingface.co" else { return request }
        var stripped = request
        stripped.setValue(nil, forHTTPHeaderField: "Authorization")
        return stripped
    }
}
