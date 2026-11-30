import Foundation
import Testing
@testable import VerdictCore

struct ModelReleaseTests {
    private let release = ModelRelease.deciderFlash

    @Test func downloadURLIsPinnedToTheRevision() {
        #expect(release.downloadURL(for: release.model).absoluteString
            == "https://huggingface.co/vblanco/pplx-decider-flash-v1.3-GGUF/resolve/27e8d8ea49ae1fe8400b379ee3c5e6552a53e954/pplx-decider-flash-v1.3-Q8_0.gguf")
    }

    @Test func aReleaseCountsAsDownloadedOnlyWhenEveryFileHasItsSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(!release.isDownloaded(in: root))

        try makeFile(release.location(of: release.model, in: root), size: release.model.size)
        #expect(!release.isDownloaded(in: root))

        try makeFile(release.location(of: release.projector, in: root), size: release.projector.size - 1)
        #expect(!release.isDownloaded(in: root))

        try makeFile(release.location(of: release.projector, in: root), size: release.projector.size)
        #expect(release.isDownloaded(in: root))
    }

    @Test func aSymlinkedFileCountsByItsTargetSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let elsewhere = root.appending(path: "elsewhere")
        for file in release.files {
            let target = elsewhere.appending(path: file.name)
            try makeFile(target, size: file.size)
            let link = release.location(of: file, in: root)
            try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        }

        #expect(release.isDownloaded(in: root))
    }

    @Test func applyingAReleaseKeepsTheOtherSettings() {
        var config = ServerConfig(port: 9300, modelPath: "/old.gguf", mmprojPath: nil, modelAlias: "old", contextSize: 4096)
        release.apply(to: &config, root: URL(filePath: "/models"))

        #expect(config.modelPath == "/models/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf")
        #expect(config.mmprojPath == "/models/pplx-decider-flash-v1.3-GGUF/mmproj-pplx-decider-flash-v1.3-BF16.gguf")
        #expect(config.modelAlias == "pplx-decider-flash-v1.3")
        #expect(config.port == 9300)
        #expect(config.contextSize == 4096)
    }
}

func temporaryFolder() throws -> URL {
    let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// A sparse file of the given size, so multi-GB model sizes cost no disk space.
func makeFile(_ url: URL, size: Int64) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil)
    let handle = try FileHandle(forWritingTo: url)
    try handle.truncate(atOffset: UInt64(size))
    try handle.close()
}
