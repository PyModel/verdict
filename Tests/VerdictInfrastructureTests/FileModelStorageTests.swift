import CryptoKit
import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct FileModelStorageTests {
    private let release = ModelRelease.deciderFlash

    @Test func aReleaseCountsAsDownloadedOnlyWhenEveryFileHasItsSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))

        #expect(!storage.hasExpectedSizes(for: release))

        try makeSparseFile(release.location(of: release.model, in: root), size: release.model.size)
        #expect(!storage.hasExpectedSizes(for: release))

        try makeSparseFile(release.location(of: release.projector, in: root), size: release.projector.size - 1)
        #expect(!storage.hasExpectedSizes(for: release))

        try makeSparseFile(release.location(of: release.projector, in: root), size: release.projector.size)
        #expect(storage.hasExpectedSizes(for: release))
    }

    @Test func siblingProjectorIgnoresProjectorsForOtherModelsInAMixedFolder() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = FileModelStorage(root: folder, verificationDirectory: folder.appending(path: ".verified"))
        for name in ["pplx-decider-v1.3-Q4_K_M.gguf", "mmproj-pplx-decider-flash-v1.3-BF16.gguf", "notes.txt"] {
            try Data().write(to: folder.appending(path: name))
        }
        let model = folder.appending(path: "pplx-decider-v1.3-Q4_K_M.gguf")
        #expect(try storage.siblingProjector(nextTo: model) == nil)

        try Data().write(to: folder.appending(path: "mmproj-pplx-decider-v1.3-BF16.gguf"))
        #expect(try storage.siblingProjector(nextTo: model)?.lastPathComponent == "mmproj-pplx-decider-v1.3-BF16.gguf")
    }

    private static func tinyRelease(model: Data, projector: Data) -> ModelRelease {
        func file(_ name: String, _ data: Data) -> ModelFile {
            ModelFile(name: name, size: Int64(data.count), sha256: HexEncoding.encode(SHA256.hash(data: data)))
        }
        return ModelRelease(
            id: "tiny",
            name: "Tiny",
            distribution: .localOnly(folderName: "tiny-GGUF"),
            model: file("tiny-Q8_0.gguf", model),
            projector: file("mmproj-tiny-F16.gguf", projector),
            alias: "tiny"
        )
    }

    @Test func discoversOnlyCompletePairsAndVerifiesThemInPlace() async throws {
        let parent = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: parent) }
        let root = parent.appending(path: "gguf")
        let storage = FileModelStorage(root: root, verificationDirectory: parent.appending(path: "verified"))
        let weights = Data("weights".utf8)
        let vision = Data("projector".utf8)
        let release = Self.tinyRelease(model: weights, projector: vision)
        let renamed = root.appending(path: "previous-download")
        let external = parent.appending(path: "configured")
        for folder in [renamed, external] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try weights.write(to: folder.appending(path: release.model.name))
        }
        func locate(_ config: URL? = nil) -> any ModelStorage {
            storage.resolvingInstallations(for: [release], near: config?.path(percentEncoded: false))
        }
        #expect(!locate().hasExpectedSizes(for: release))
        try vision.write(to: renamed.appending(path: release.projector.name))
        let resolved = locate()
        #expect(resolved.folder(for: release).resolvingSymlinksInPath().path == renamed.resolvingSymlinksInPath().path)
        #expect(resolved.hasExpectedSizes(for: release))
        let partial = renamed.appending(path: release.model.name + ".part")
        try weights.write(to: partial)
        _ = try resolved.prepareFolder(for: release)
        #expect(FileManager.default.fileExists(atPath: partial.path))
        try await resolved.verifyInstalledFile(release.model, of: release)
        #expect(resolved.isVerified(release.model, of: release))
        #expect(!FileManager.default.fileExists(atPath: release.folder(in: root).path))

        try vision.write(to: external.appending(path: release.projector.name))
        let configured = external.appending(path: release.model.name)
        #expect(locate(configured).folder(for: release).path == external.path)
        try weights.write(to: root.appending(path: release.model.name))
        try vision.write(to: root.appending(path: release.projector.name))
        #expect(locate().folder(for: release).path == root.path)
    }

    @Test func installRejectsWrongSizeAndChecksumAndLeavesNoPartialFile() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let release = Self.tinyRelease(model: Data("model-bytes".utf8), projector: Data("proj".utf8))
        let folder = try storage.prepareFolder(for: release)
        let destination = release.location(of: release.model, in: root)

        for (payload, expected) in [(Data("short".utf8), "wrong size"), (Data("MODEL-BYTES".utf8), "checksum")] {
            let temporary = root.appending(path: "download.tmp")
            try payload.write(to: temporary)
            do {
                try await storage.installVerifiedFile(from: temporary, file: release.model, of: release)
                Issue.record("installed a file with the \(expected)")
            } catch {
                #expect(error.localizedDescription.contains(expected))
            }
            #expect(!FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)))
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).isEmpty)
        }

        let temporary = root.appending(path: "download.tmp")
        try Data("model-bytes".utf8).write(to: temporary)
        try await storage.installVerifiedFile(from: temporary, file: release.model, of: release)
        #expect(storage.isVerified(release.model, of: release))
        #expect(!FileManager.default.fileExists(atPath: temporary.path(percentEncoded: false)))
    }

    @Test func aVerificationStampIsDroppedWhenTheFileChanges() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let release = Self.tinyRelease(model: Data("model-bytes".utf8), projector: Data("proj".utf8))
        _ = try storage.prepareFolder(for: release)
        let location = release.location(of: release.model, in: root)
        try Data("model-bytes".utf8).write(to: location)

        #expect(!storage.isVerified(release.model, of: release))
        try await storage.verifyInstalledFile(release.model, of: release)
        #expect(storage.isVerified(release.model, of: release))

        try Data("MODEL-BYTES".utf8).write(to: location)
        #expect(!storage.isVerified(release.model, of: release))
        await #expect(throws: ModelDownloadError.self) {
            try await storage.verifyInstalledFile(release.model, of: release)
        }
        #expect(FileManager.default.fileExists(atPath: location.path(percentEncoded: false)))
    }

    @Test func aSymlinkedFileCountsByItsTargetSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let elsewhere = root.appending(path: "elsewhere")
        for file in release.files {
            let target = elsewhere.appending(path: file.name)
            try makeSparseFile(target, size: file.size)
            let link = release.location(of: file, in: root)
            try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        }

        #expect(storage.hasExpectedSizes(for: release))
    }

    @Test func siblingProjectorPrefersBF16() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let model = root.appending(path: "pplx-decider-v1.3-Q4_K_M.gguf")
        let q8Proj = root.appending(path: "mmproj-pplx-decider-v1.3-Q8_0.gguf")
        let bf16Proj = root.appending(path: "mmproj-pplx-decider-v1.3-BF16.gguf")
        try Data().write(to: model)
        try Data().write(to: q8Proj)
        try Data().write(to: bf16Proj)

        #expect(try storage.siblingProjector(nextTo: model)?.lastPathComponent == "mmproj-pplx-decider-v1.3-BF16.gguf")
    }

    @Test func checksumAndFreeSpaceChecksWork() async throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "abc.txt")
        try Data("abc".utf8).write(to: file)

        #expect(try await FileModelStorage.sha256(of: file) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(HexEncoding.encode([0x00, 0x0a, 0x7f, 0xff]) == "000a7fff")
        #expect(HexEncoding.encode([]) == "")
        #expect(throws: ModelDownloadError.self) { try FileModelStorage.requireFreeSpace(Int64.max / 2, at: root) }
        try FileModelStorage.requireFreeSpace(0, at: root)
        try FileModelStorage.requireFreeSpace(1_000, at: root)
    }

    @Test func preparingAFolderRemovesPartialFilesLeftByAnEarlierRun() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = FileModelStorage(root: root, verificationDirectory: root.appending(path: ".verified"))
        let release = Self.tinyRelease(model: Data("model-bytes".utf8), projector: Data("proj".utf8))
        let folder = try storage.prepareFolder(for: release)
        let leftover = release.location(of: release.model, in: root).appendingPathExtension("part")
        let unrelated = folder.appending(path: "notes.txt")
        try Data("half".utf8).write(to: leftover)
        try Data("keep".utf8).write(to: unrelated)

        _ = try storage.prepareFolder(for: release)

        #expect(!FileManager.default.fileExists(atPath: leftover.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: unrelated.path(percentEncoded: false)))
    }
}
