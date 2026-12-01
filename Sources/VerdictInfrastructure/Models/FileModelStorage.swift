import CryptoKit
import Darwin
import Foundation
import VerdictDomain

public struct FileModelStorage: ModelStorage {
    public static let spareBytes: Int64 = 1_000_000_000

    public let root: URL

    public init(root: URL = AppPaths.standard.modelsRoot) {
        self.root = root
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
        let url = release.location(of: file, in: root)
        return Self.hasExpectedSize(url, file)
    }

    public func hasExpectedSizes(for release: ModelRelease) -> Bool {
        release.files.allSatisfy { hasExpectedSize(for: $0, of: release) }
    }

    public func matches(_ release: ModelRelease, config: ServerConfig) -> Bool {
        let configured = URL(filePath: config.modelPath).resolvingSymlinksInPath().path(percentEncoded: false)
        let expected = release.location(of: release.model, in: root).resolvingSymlinksInPath().path(percentEncoded: false)
        return configured == expected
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
        let folder = release.folder(in: root)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    public func requireFreeSpace(_ bytes: Int64, for release: ModelRelease) throws {
        try Self.requireFreeSpace(bytes, at: release.folder(in: root))
    }

    public func installVerifiedFile(from temporaryURL: URL, file: ModelFile, of release: ModelRelease) async throws {
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        let destination = release.location(of: file, in: root)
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
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
        try Self.replaceAtomically(destination, with: partial, named: file.name)
    }

    public static func hasExpectedSize(_ url: URL, _ file: ModelFile) -> Bool {
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        return (attributes?[.size] as? NSNumber)?.int64Value == file.size
    }

    public static func requireFreeSpace(_ bytes: Int64, at folder: URL) throws {
        guard bytes > 0 else { return }
        let values = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let needed = bytes + spareBytes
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
