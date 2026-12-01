import Foundation
import Testing
@testable import VerdictCore

struct ModelReleaseTests {
    private let release = ModelRelease.deciderFlash

    @Test func downloadURLIsPinnedToTheRevision() {
        #expect(release.downloadURL(for: release.model).absoluteString
            == "https://huggingface.co/py-model/pplx-decider-flash-v1.3-GGUF/resolve/044f697fd26df82d81500529310ddbca5177b5d2/pplx-decider-flash-v1.3-Q8_0.gguf")
    }

    @Test func aReleaseCountsAsDownloadedOnlyWhenEveryFileHasItsSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(!release.hasExpectedSizes(in: root))

        try makeSparseFile(release.location(of: release.model, in: root), size: release.model.size)
        #expect(!release.hasExpectedSizes(in: root))

        try makeSparseFile(release.location(of: release.projector, in: root), size: release.projector.size - 1)
        #expect(!release.hasExpectedSizes(in: root))

        try makeSparseFile(release.location(of: release.projector, in: root), size: release.projector.size)
        #expect(release.hasExpectedSizes(in: root))
    }

    @Test func aSymlinkedFileCountsByItsTargetSize() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let elsewhere = root.appending(path: "elsewhere")
        for file in release.files {
            let target = elsewhere.appending(path: file.name)
            try makeSparseFile(target, size: file.size)
            let link = release.location(of: file, in: root)
            try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        }

        #expect(release.hasExpectedSizes(in: root))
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

    @Test func catalogIncludesFlashAndBoth27BTiers() {
        #expect(ModelRelease.catalog.map(\.id) == [
            ModelRelease.deciderFlash.id,
            ModelRelease.decider27BQ4.id,
            ModelRelease.decider27BQ8.id,
        ])
        #expect(ModelRelease.deciderFlash.isDownloadable)
        #expect(!ModelRelease.decider27BQ4.isDownloadable)
        #expect(!ModelRelease.decider27BQ8.isDownloadable)
    }

    @Test func memoryFitClassifiesMacMemoryTiers() {
        let giB = ModelRelease.gibibyte
        #expect(ModelRelease.deciderFlash.memoryFit(forPhysicalMemory: 8 * giB) == .supported)
        #expect(ModelRelease.deciderFlash.memoryFit(forPhysicalMemory: 16 * giB) == .recommended)
        #expect(ModelRelease.decider27BQ4.memoryFit(forPhysicalMemory: 16 * giB) == .insufficient)
        #expect(ModelRelease.decider27BQ4.memoryFit(forPhysicalMemory: 24 * giB) == .supported)
        #expect(ModelRelease.decider27BQ4.memoryFit(forPhysicalMemory: 32 * giB) == .recommended)
        #expect(ModelRelease.decider27BQ8.memoryFit(forPhysicalMemory: 36 * giB) == .insufficient)
        #expect(ModelRelease.decider27BQ8.memoryFit(forPhysicalMemory: 48 * giB) == .supported)
        #expect(ModelRelease.decider27BQ8.memoryFit(forPhysicalMemory: 64 * giB) == .recommended)
    }

    @Test func runtimeDefaultsAdaptToMemoryAndModelSize() {
        let giB = ModelRelease.gibibyte
        let flash8 = ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 8 * giB)
        #expect(flash8 == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))

        let flash16 = ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 16 * giB)
        #expect(flash16 == ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: nil))

        let q4On32 = ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 32 * giB)
        #expect(q4On32 == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))

        let q4On64 = ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 64 * giB)
        #expect(q4On64 == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: nil))

        let q8On128 = ModelRelease.decider27BQ8.runtimeDefaults(forPhysicalMemory: 128 * giB)
        #expect(q8On128 == ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: nil))
    }

    @Test func matchingFindsTheConfiguredReleaseInCatalog() {
        let root = URL(filePath: "/models")
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        ModelRelease.decider27BQ4.apply(to: &config, root: root)
        #expect(ModelRelease.matching(config: config, root: root) == .decider27BQ4)
    }

    @Test func siblingProjectorPrefersBF16AndAliasStripsQuantSuffix() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = root.appending(path: "pplx-decider-v1.3-Q4_K_M.gguf")
        let q8Proj = root.appending(path: "mmproj-pplx-decider-v1.3-Q8_0.gguf")
        let bf16Proj = root.appending(path: "mmproj-pplx-decider-v1.3-BF16.gguf")
        try Data().write(to: model)
        try Data().write(to: q8Proj)
        try Data().write(to: bf16Proj)

        #expect(ModelRelease.siblingProjector(nextTo: model)?.lastPathComponent == "mmproj-pplx-decider-v1.3-BF16.gguf")
        #expect(ModelRelease.inferredAlias(from: model) == "pplx-decider-v1.3")
        #expect(ModelRelease.inferredAlias(from: root.appending(path: "custom.gguf")) == "custom")
    }
}

func temporaryFolder() throws -> URL {
    let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

func makeSparseFile(_ url: URL, size: Int64) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil)
    let handle = try FileHandle(forWritingTo: url)
    try handle.truncate(atOffset: UInt64(size))
    try handle.close()
}
