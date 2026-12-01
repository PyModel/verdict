import Foundation
import Testing
@testable import VerdictDomain

struct ModelReleaseDomainTests {
    private let release = ModelRelease.deciderFlash

    @Test func downloadURLIsPinnedToTheRevision() throws {
        let source = try #require(release.distribution.hostedSource)
        #expect(source.downloadURL(for: release.model).absoluteString
            == "https://huggingface.co/py-model/pplx-decider-flash-v1.3-GGUF/resolve/044f697fd26df82d81500529310ddbca5177b5d2/pplx-decider-flash-v1.3-Q8_0.gguf")
    }

    @Test func applyingAReleaseKeepsTheOtherSettings() throws {
        let port = try #require(ServerPort(rawValue: 9300))
        var config = ServerConfig(port: port, modelPath: "/old.gguf", mmprojPath: nil, modelAlias: "old", contextSize: 4096)
        release.apply(to: &config, root: URL(filePath: "/models"))

        #expect(config.modelPath == "/models/pplx-decider-flash-v1.3-GGUF/pplx-decider-flash-v1.3-Q8_0.gguf")
        #expect(config.mmprojPath == "/models/pplx-decider-flash-v1.3-GGUF/mmproj-pplx-decider-flash-v1.3-BF16.gguf")
        #expect(config.modelAlias == "pplx-decider-flash-v1.3")
        #expect(config.port == port)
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
        #expect(ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 8 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))
        #expect(ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 16 * giB)
            == ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16))
        #expect(ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 32 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))
        #expect(ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 64 * giB)
            == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .f16))
        #expect(ModelRelease.decider27BQ8.runtimeDefaults(forPhysicalMemory: 128 * giB)
            == ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16))
    }

    @Test func matchingFindsTheConfiguredReleaseInCatalog() {
        let root = URL(filePath: "/models")
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        ModelRelease.decider27BQ4.apply(to: &config, root: root)
        #expect(ModelRelease.matching(config: config, root: root) == .decider27BQ4)
    }

    @Test func preferredProjectorPrefersBF16AndAliasStripsQuantSuffix() {
        let candidates = [
            URL(filePath: "/models/pplx-decider-v1.3-Q4_K_M.gguf"),
            URL(filePath: "/models/mmproj-pplx-decider-v1.3-Q8_0.gguf"),
            URL(filePath: "/models/mmproj-pplx-decider-v1.3-BF16.gguf"),
        ]
        #expect(ModelRelease.preferredProjector(among: candidates)?.lastPathComponent == "mmproj-pplx-decider-v1.3-BF16.gguf")
        #expect(ModelRelease.inferredAlias(from: URL(filePath: "/models/pplx-decider-v1.3-Q4_K_M.gguf")) == "pplx-decider-v1.3")
        #expect(ModelRelease.inferredAlias(from: URL(filePath: "/models/custom.gguf")) == "custom")
    }

    @Test func aWellFormedTokenIsTrimmedAcceptedAndRedacted() throws {
        let token = try #require(HuggingFaceToken("  hf_AbC123def456\n"))
        #expect(token.rawValue == "hf_AbC123def456")
        #expect(String(describing: token) == "<redacted>")
        #expect(String(reflecting: token) == "<redacted>")
    }

    @Test(arguments: [
        "",
        "abc_123456789",
        "hf_",
        "hf_abc",
        "hf_abc def123",
        "hf_abc\"; rm -rf",
        "hf_é12345678",
        "hf_" + String(repeating: "a", count: 300),
    ])
    func malformedTokensAreRejected(raw: String) {
        #expect(HuggingFaceToken(raw) == nil)
    }
}
