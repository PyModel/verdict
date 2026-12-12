import CryptoKit
import Darwin
import Foundation
import VerdictDomain

public struct FileModelStorage: ModelStorage {
    public static let spareBytes: Int64 = 1_000_000_000

    public let root: URL
    private let verificationDirectory: URL
    private var existingFolders: [ModelRelease.ID: URL] = [:]

    public init(root: URL, verificationDirectory: URL) {
        self.root = root
        self.verificationDirectory = verificationDirectory
    }

    public func resolvingInstallations(for releases: [ModelRelease], near configuredModelPath: String?) -> any ModelStorage {
        var result = self
        result.existingFolders = [:]
        let configuredFolder = configuredModelPath.flatMap { $0.isEmpty ? nil : URL(filePath: $0).deletingLastPathComponent() }
        let children = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])) ?? []
        let folders = children.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.path < $1.path }
        for release in releases {
            let managed = release.folder(in: root)
            let candidates = [configuredFolder, managed, root].compactMap { $0 } + folders
            if let found = candidates.first(where: { Self.contains(release, in: $0) }),
               found.resolvingSymlinksInPath().standardizedFileURL.path != managed.resolvingSymlinksInPath().standardizedFileURL.path {
                result.existingFolders[release.id] = found
            }
        }
        return result
    }

    public func folder(for release: ModelRelease) -> URL {
        existingFolders[release.id] ?? release.folder(in: root)
    }

    private static func contains(_ release: ModelRelease, in folder: URL) -> Bool {
        release.files.allSatisfy { hasExpectedSize(folder.appending(path: $0.name), $0) }
    }

    private func location(of file: ModelFile, for release: ModelRelease) -> URL {
        folder(for: release).appending(path: file.name)
    }

    public func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    public func fileSize(atPath path: String) -> Int64? {
        let resolved = URL(filePath: path).resolvingSymlinksInPath().path(percentEncoded: false)
        let attributes = try? FileManager.default.attributesOfItem(atPath: resolved)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    public func hasExpectedSize(for file: ModelFile, of release: ModelRelease) -> Bool {
        let url = location(of: file, for: release)
        return Self.hasExpectedSize(url, file)
    }

    public func hasExpectedSizes(for release: ModelRelease) -> Bool {
        release.files.allSatisfy { hasExpectedSize(for: $0, of: release) }
    }

    public func matches(_ release: ModelRelease, config: ServerConfig) -> Bool {
        let configured = URL(filePath: config.modelPath).resolvingSymlinksInPath().path(percentEncoded: false)
        let expected = location(of: release.model, for: release).resolvingSymlinksInPath().path(percentEncoded: false)
        if configured == expected { return true }
        let url = URL(filePath: config.modelPath)
        return url.lastPathComponent == release.model.name && Self.contains(release, in: url.deletingLastPathComponent())
    }

    public func siblingProjector(nextTo modelURL: URL) throws -> URL? {
        guard let model = GGUFFileName(path: modelURL.path(percentEncoded: false)) else { return nil }
        let folder = modelURL.deletingLastPathComponent()
        let siblings = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let names = siblings.compactMap { GGUFFileName(path: $0.path(percentEncoded: false)) }
        guard let projector = model.projector(among: names) else { return nil }
        return folder.appending(path: projector.fileName)
    }

    public func prepareFolder(for release: ModelRelease) throws -> URL {
        let folder = folder(for: release)
        if existingFolders[release.id] != nil {
            guard hasExpectedSizes(for: release) else {
                throw ModelDownloadError(message: "The detected model files changed. Reopen model setup to check the folder again.")
            }
            return folder
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in release.files {
            try? FileManager.default.removeItem(at: location(of: file, for: release).appendingPathExtension("part"))
        }
        return folder
    }

    public func isVerified(_ file: ModelFile, of release: ModelRelease) -> Bool {
        guard let identity = Self.identity(of: location(of: file, for: release)),
              let data = try? Data(contentsOf: stampURL(for: file, of: release)),
              let stamp = try? JSONDecoder().decode(VerificationStamp.self, from: data)
        else { return false }
        return stamp == VerificationStamp(sha256: file.sha256, identity: identity)
    }

    public func verifyInstalledFile(_ file: ModelFile, of release: ModelRelease) async throws {
        let location = location(of: file, for: release)
        guard Self.hasExpectedSize(location, file) else {
            throw ModelDownloadError(message: "\(file.name) has the wrong size. Replace it with the published file.")
        }
        guard try await Self.sha256(of: location) == file.sha256 else {
            throw ModelDownloadError(message: "\(file.name) failed its checksum. Replace it with the published file.")
        }
        try recordVerification(of: file, of: release)
    }

    public func requireFreeSpace(_ bytes: Int64, for release: ModelRelease) throws {
        try Self.requireFreeSpace(bytes, at: folder(for: release))
    }

    public func installVerifiedFile(from temporaryURL: URL, file: ModelFile, of release: ModelRelease) async throws {
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        guard existingFolders[release.id] == nil else {
            throw ModelDownloadError(message: "Verdict won't overwrite files in a detected model folder.")
        }
        let destination = location(of: file, for: release)
        let partial = destination.appendingPathExtension("part")

        try? FileManager.default.removeItem(at: partial)
        try FileManager.default.moveItem(at: temporaryURL, to: partial)
        do {
            guard Self.hasExpectedSize(partial, file) else {
                throw ModelDownloadError(message: "\(file.name) has the wrong size. Try again.")
            }
            guard try await Self.sha256(of: partial) == file.sha256 else {
                throw ModelDownloadError(message: "\(file.name) failed its checksum. Try again.")
            }
            try Self.replaceAtomically(destination, with: partial, named: file.name)
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
        try recordVerification(of: file, of: release)
    }

    private struct VerificationStamp: Codable, Equatable {
        let sha256: String
        let identity: FileIdentity
    }

    private struct FileIdentity: Codable, Equatable {
        let size: Int64
        let modified: Date
        let inode: UInt64
        let device: UInt64
    }

    private func stampURL(for file: ModelFile, of release: ModelRelease) -> URL {
        verificationDirectory.appending(path: "\(release.distribution.folderName)-\(file.name).verified.json")
    }

    private func recordVerification(of file: ModelFile, of release: ModelRelease) throws {
        guard let identity = Self.identity(of: location(of: file, for: release)) else {
            throw ModelDownloadError(message: "\(file.name) disappeared after verification.")
        }
        try FileManager.default.createDirectory(at: verificationDirectory, withIntermediateDirectories: true)
        let stamp = try JSONEncoder().encode(VerificationStamp(sha256: file.sha256, identity: identity))
        try stamp.write(to: stampURL(for: file, of: release), options: .atomic)
    }

    private static func identity(of url: URL) -> FileIdentity? {
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              let modified = attributes[.modificationDate] as? Date,
              let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
              let device = (attributes[.systemNumber] as? NSNumber)?.uint64Value
        else { return nil }
        return FileIdentity(size: size, modified: modified, inode: inode, device: device)
    }

    public static func hasExpectedSize(_ url: URL, _ file: ModelFile) -> Bool {
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        return attributes?[.type] as? FileAttributeType == .typeRegular && (attributes?[.size] as? NSNumber)?.int64Value == file.size
    }

    static func requiredDownloadSpace(_ bytes: Int64) -> Int64 {
        guard bytes > 0 else { return 0 }
        let (sum, overflow) = bytes.addingReportingOverflow(spareBytes)
        return overflow ? Int64.max : sum
    }

    public static func requireFreeSpace(_ bytes: Int64, at folder: URL) throws {
        let needed = requiredDownloadSpace(bytes)
        guard needed > 0 else { return }
        let values = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = values.volumeAvailableCapacityForImportantUsage, available < needed {
            let format = ByteCountFormatStyle(style: .file)
            throw ModelDownloadError(message: "Not enough disk space: \(format.format(needed)) needed, \(format.format(available)) free.")
        }
    }

    public static func replaceAtomically(_ destination: URL, with verified: URL, named name: String) throws {
        guard rename(verified.path(percentEncoded: false), destination.path(percentEncoded: false)) == 0 else {
            throw ModelDownloadError(message: "Could not move \(name) into place (errno \(errno)).")
        }
    }

    @concurrent
    public static func sha256(of url: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 8 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: chunk)
        }
        return HexEncoding.encode(hasher.finalize())
    }
}
