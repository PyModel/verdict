import Foundation
import Testing
@testable import VerdictDomain

struct ModelReleaseDomainTests {
    private let release = ModelRelease.deciderFlash

    @Test func downloadURLIsPinnedToTheRevision() throws {
        let source = try #require(release.distribution.hostedSource)
        #expect(try source.downloadURL(for: release.model).absoluteString
            == "https://huggingface.co/py-model/pplx-decider-flash-v1.3-GGUF/resolve/044f697fd26df82d81500529310ddbca5177b5d2/pplx-decider-flash-v1.3-Q8_0.gguf")
        let nested = ModelFile(name: "vision/mmproj F16.gguf", size: 1, sha256: "")
        #expect(try source.downloadURL(for: nested).absoluteString
            == "https://huggingface.co/py-model/pplx-decider-flash-v1.3-GGUF/resolve/044f697fd26df82d81500529310ddbca5177b5d2/vision/mmproj%20F16.gguf")
    }

    @Test func clef2DownloadPinsTheModelAndProjectorToTheSamePublicRevision() throws {
        let release = ModelRelease.clef2Q4
        let source = try #require(release.distribution.hostedSource)
        let base = "https://huggingface.co/py-model/clef-2-GGUF/resolve/e48b373cdbf26e2e6fb7cfa4b3345d88b3fb6238/"
        #expect(try source.downloadURL(for: release.model).absoluteString == base + "clef-2-Q4_K_M.gguf")
        #expect(try source.downloadURL(for: release.projector).absoluteString == base + "mmproj-clef-2-BF16.gguf")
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

    @Test func catalogIncludesDeciderAndClef2Tiers() {
        #expect(ModelRelease.catalog.map(\.id) == [
            ModelRelease.deciderFlash.id,
            ModelRelease.decider27BQ4.id,
            ModelRelease.decider27BQ8.id,
            ModelRelease.clef2Q4.id,
            ModelRelease.clef2Q8.id,
        ])
        #expect(ModelRelease.deciderFlash.isDownloadable)
        #expect(!ModelRelease.decider27BQ4.isDownloadable)
        #expect(!ModelRelease.decider27BQ8.isDownloadable)
        #expect(ModelRelease.clef2Q4.isDownloadable)
        #expect(!ModelRelease.clef2Q8.isDownloadable)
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
        #expect(ModelRelease.clef2Q4.memoryFit(forPhysicalMemory: 32 * giB) == .insufficient)
        #expect(ModelRelease.clef2Q4.memoryFit(forPhysicalMemory: 36 * giB) == .supported)
        #expect(ModelRelease.clef2Q4.memoryFit(forPhysicalMemory: 48 * giB) == .recommended)
        #expect(ModelRelease.clef2Q8.memoryFit(forPhysicalMemory: 48 * giB) == .insufficient)
        #expect(ModelRelease.clef2Q8.memoryFit(forPhysicalMemory: 64 * giB) == .recommended)
    }

    @Test func runtimeDefaultsAdaptToMemoryAndModelSize() {
        let giB = ModelRelease.gibibyte
        #expect(ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 8 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))
        #expect(ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 16 * giB)
            == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .q8_0))
        #expect(ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 24 * giB)
            == ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16))
        #expect(ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 32 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0))
        #expect(ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 64 * giB)
            == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .f16))
        #expect(ModelRelease.decider27BQ4.runtimeDefaults(forPhysicalMemory: 96 * giB)
            == ModelRuntimeDefaults(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536, kvCacheType: .f16))
        #expect(ModelRelease.decider27BQ8.runtimeDefaults(forPhysicalMemory: 128 * giB)
            == ModelRuntimeDefaults(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536, kvCacheType: .f16))
        #expect(ModelRelease.clef2Q4.runtimeDefaults(forPhysicalMemory: 48 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .f16))
        #expect(ModelRelease.clef2Q4.runtimeDefaults(forPhysicalMemory: 64 * giB)
            == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 1, batchSize: 32_768, kvCacheType: .f16))
        #expect(ModelRelease.clef2Q8.runtimeDefaults(forPhysicalMemory: 64 * giB)
            == ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .f16))
        #expect(ModelRelease.clef2Q8.runtimeDefaults(forPhysicalMemory: 96 * giB)
            == ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 1, batchSize: 32_768, kvCacheType: .f16))
    }

    @Test(arguments: [
        (ModelRelease.deciderFlash, UInt64(16), 16_384, 32_768),
        (ModelRelease.deciderFlash, UInt64(24), 32_768, 65_536),
        (ModelRelease.decider27BQ4, UInt64(48), 16_384, 32_768),
        (ModelRelease.decider27BQ4, UInt64(96), 32_768, 131_072),
        (ModelRelease.decider27BQ8, UInt64(64), 16_384, 32_768),
        (ModelRelease.decider27BQ8, UInt64(96), 32_768, 131_072),
        (ModelRelease.clef2Q4, UInt64(64), 16_384, 32_768),
        (ModelRelease.clef2Q8, UInt64(96), 16_384, 32_768),
    ])
    func eachTierStartsAtItsExactMemorySize(release: ModelRelease, gigabytes: UInt64, below: Int, from: Int) {
        let edge = gigabytes * ModelRelease.gibibyte
        #expect(release.runtimeDefaults(forPhysicalMemory: edge - 1).contextSize == below)
        #expect(release.runtimeDefaults(forPhysicalMemory: edge).contextSize == from)
    }

    @Test func aSixteenGigabyteMacNeverGetsTheBatchThatRanOutOfMetalMemoryOnOne() {
        let defaults = ModelRelease.deciderFlash.runtimeDefaults(forPhysicalMemory: 17_179_869_184)
        #expect(defaults.batchSize < 32_768)
    }

    @Test func eachSmallerRuntimeStepsDownOneTierUntilNoneIsLeft() {
        let flash = ModelRelease.deciderFlash
        let wide = RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768)
        let middle = RuntimeSizes(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384)
        let small = RuntimeSizes(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384)
        #expect(flash.smallerRuntime(than: wide)?.sizes == middle)
        #expect(flash.smallerRuntime(than: middle)?.sizes == small)
        #expect(flash.smallerRuntime(than: small) == nil)
    }

    @Test func runtimeDefaultsStayBelowSizesThatRanOutOfMemory() {
        let flash = ModelRelease.deciderFlash
        let wide = RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768)
        let middle = RuntimeSizes(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384)
        let small = RuntimeSizes(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384)
        let mac = 32 * ModelRelease.gibibyte
        #expect(flash.runtimeDefaults(forPhysicalMemory: mac, below: nil).sizes == wide)
        #expect(flash.runtimeDefaults(forPhysicalMemory: mac, below: wide).sizes == middle)
        #expect(flash.runtimeDefaults(forPhysicalMemory: mac, below: middle).sizes == small)
        #expect(flash.runtimeDefaults(forPhysicalMemory: 8 * ModelRelease.gibibyte, below: wide).sizes == small)
        #expect(flash.runtimeDefaults(forPhysicalMemory: mac, below: small).sizes == wide)
    }

    @Test func everyDefaultVerdictChoseIsRecognisedAsItsOwn() {
        for release in ModelRelease.catalog {
            for gigabytes: UInt64 in [8, 16, 24, 32, 48, 64, 96, 128, 192] {
                let sizes = release.runtimeDefaults(forPhysicalMemory: gigabytes * ModelRelease.gibibyte).sizes
                #expect(ModelRelease.verdictChosenRuntimeSizes.contains(sizes))
            }
        }
        #expect(ModelRelease.verdictChosenRuntimeSizes.contains(RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768)))
        #expect(!ModelRelease.verdictChosenRuntimeSizes.contains(RuntimeSizes(contextSize: 50_000, parallelSlots: 2, batchSize: 25_000)))
    }

    @Test(arguments: ModelRelease.catalog)
    func everyDefaultBatchHoldsAWholeSlot(release: ModelRelease) {
        for gigabytes: UInt64 in [8, 16, 24, 32, 48, 64, 96, 128, 192] {
            let defaults = release.runtimeDefaults(forPhysicalMemory: gigabytes * ModelRelease.gibibyte)
            #expect(defaults.contextSize % defaults.parallelSlots == 0)
            #expect(defaults.batchSize == defaults.contextSize / defaults.parallelSlots, "\(release.id) at \(gigabytes) GB")
        }
    }

    @Test(arguments: [
        ("/m/pplx-decider-flash-v1.3-Q8_0.gguf", "Q8_0", "pplx-decider-flash-v1.3", false),
        ("/m/pplx-decider-v1.3-Q4_K_M.gguf", "Q4_K_M", "pplx-decider-v1.3", false),
        ("/m/clef-2-Q4_K_M.gguf", "Q4_K_M", "clef-2", false),
        ("/m/clef-2-Q8_0.gguf", "Q8_0", "clef-2", false),
        ("/m/mmproj-clef-2-BF16.gguf", "BF16", "clef-2", true),
        ("/m/model.IQ3_XXS.gguf", "IQ3_XXS", "model", false),
        ("/m/Qwen3-8B.gguf", nil, "Qwen3-8B", false),
        ("/m/my-model.gguf", nil, "my-model", false),
        ("/m/custom-Qwen.gguf", nil, "custom-Qwen", false),
        ("/m/model-v1.3.gguf", nil, "model-v1.3", false),
        ("/m/mmproj-pplx-decider-v1.3-BF16.gguf", "BF16", "pplx-decider-v1.3", true),
        ("/m/mmproj-F16.gguf", "F16", "", true),
        ("/m/Qwen3-235B-A22B-Q4_K_M-00001-of-00003.gguf", "Q4_K_M", "Qwen3-235B-A22B", false),
        ("/m/gpt-oss-20b-MXFP4.gguf", "MXFP4", "gpt-oss-20b", false),
        ("/m/BitNet-2B-TQ1_0.gguf", "TQ1_0", "BitNet-2B", false),
    ] as [(String, String?, String, Bool)])
    func fileNamesSplitIntoModelNameAndQuantization(path: String, quantization: String?, modelName: String, isProjector: Bool) throws {
        let name = try #require(GGUFFileName(path: path))
        #expect(name.quantization == quantization)
        #expect(name.modelName == modelName)
        #expect(name.isProjector == isProjector)
    }

    @Test func aLaterShardNamesItsFirstPart() throws {
        #expect(try #require(GGUFFileName(path: "/m/Q-Q4_K_M-00002-of-00003.gguf")).firstShardFileName == "Q-Q4_K_M-00001-of-00003.gguf")
        #expect(try #require(GGUFFileName(path: "/m/Q-Q4_K_M-00001-of-00003.gguf")).firstShardFileName == nil)
        #expect(try #require(GGUFFileName(path: "/m/Q-Q4_K_M.gguf")).firstShardFileName == nil)
    }

    @Test func pathsThatAreNotGGUFFilesHaveNoName() {
        for path in ["", "/", "/m/model.bin", "/m/.gguf", "relative-dir-name"] {
            #expect(GGUFFileName(path: path) == nil, "\(path)")
        }
        #expect(ServerConfig(modelPath: "", mmprojPath: nil).modelVariant == nil)
        #expect(ServerConfig(modelPath: "/m/Qwen3-8B.gguf", mmprojPath: nil).modelVariant == nil)
        #expect(ServerConfig(modelPath: "/m/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil).modelVariant == "Q8_0")
    }

    @Test func projectorMustBelongToTheModelUnlessItIsTheOnlyOne() throws {
        let model = try #require(GGUFFileName(path: "/m/pplx-decider-v1.3-Q4_K_M.gguf"))
        let names = [
            "/m/pplx-decider-v1.3-Q4_K_M.gguf",
            "/m/mmproj-pplx-decider-flash-v1.3-BF16.gguf",
            "/m/mmproj-pplx-decider-v1.3-Q8_0.gguf",
            "/m/mmproj-pplx-decider-v1.3-BF16.gguf",
        ].compactMap { GGUFFileName(path: $0) }
        #expect(model.projector(among: names)?.fileName == "mmproj-pplx-decider-v1.3-BF16.gguf")

        let otherModelsOnly = names.filter { $0.modelName != "pplx-decider-v1.3" || !$0.isProjector }
        #expect(model.projector(among: otherModelsOnly + [try #require(GGUFFileName(path: "/m/mmproj-other-F16.gguf"))]) == nil)

        let generic = try #require(GGUFFileName(path: "/m/mmproj-F16.gguf"))
        #expect(model.projector(among: [generic]) == generic)
        let genericModel = try #require(GGUFFileName(path: "/m/mmproj-model-f16.gguf"))
        #expect(model.projector(among: [genericModel]) == genericModel)
        let soleOther = try #require(GGUFFileName(path: "/m/mmproj-pplx-decider-flash-v1.3-BF16.gguf"))
        #expect(model.projector(among: [soleOther]) == nil)
        #expect(model.projector(among: []) == nil)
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
