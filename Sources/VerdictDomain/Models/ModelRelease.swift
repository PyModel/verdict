import Foundation

public struct ModelFile: Hashable, Sendable {
    public let name: String
    public let size: Int64
    public let sha256: String

    public init(name: String, size: Int64, sha256: String) {
        self.name = name
        self.size = size
        self.sha256 = sha256
    }
}

public struct HuggingFaceSource: Hashable, Sendable {
    public let repo: String
    public let revision: String

    init(uncheckedRepo repo: String, revision: String) {
        self.repo = repo
        self.revision = revision
    }

    public var folderName: String {
        repo.split(separator: "/").last.map(String.init) ?? repo
    }

    public func downloadURL(for file: ModelFile) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "huggingface.co"
        let segments: [Substring] = repo.split(separator: "/") + ["resolve", Substring(revision)] + file.name.split(separator: "/")
        components.path = "/" + segments.map(String.init).joined(separator: "/")
        guard let url = components.url else {
            throw ModelDownloadError(message: "\(file.name) has no valid download address.")
        }
        return url
    }
}

public enum ModelDistribution: Hashable, Sendable {
    case huggingFace(HuggingFaceSource)
    case localOnly(folderName: String)

    public var folderName: String {
        switch self {
        case .huggingFace(let source): source.folderName
        case .localOnly(let folderName): folderName
        }
    }

    public var hostedSource: HuggingFaceSource? {
        if case .huggingFace(let source) = self { source } else { nil }
    }
}

public enum MemoryFit: Equatable, Hashable, Sendable {
    case recommended
    case supported
    case insufficient
}

public struct ModelRuntimeDefaults: Equatable, Hashable, Sendable {
    public let contextSize: Int
    public let parallelSlots: Int
    public let batchSize: Int
    public let kvCacheType: KVCacheType

    public init(contextSize: Int, parallelSlots: Int, batchSize: Int, kvCacheType: KVCacheType = .f16) {
        self.contextSize = contextSize
        self.parallelSlots = parallelSlots
        self.batchSize = batchSize
        self.kvCacheType = kvCacheType
    }

    public var sizes: RuntimeSizes {
        RuntimeSizes(contextSize: contextSize, parallelSlots: parallelSlots, batchSize: batchSize)
    }
}

struct RuntimeTiers {
    let below: [(gibibytes: UInt64, defaults: ModelRuntimeDefaults)]
    let otherwise: ModelRuntimeDefaults

    func defaults(forPhysicalMemory bytes: UInt64) -> ModelRuntimeDefaults {
        below.first { bytes < $0.gibibytes * ModelRelease.gibibyte }?.defaults ?? otherwise
    }

    var all: [ModelRuntimeDefaults] {
        below.map(\.defaults) + [otherwise]
    }
}

public struct ModelRelease: Hashable, Identifiable, Sendable {
    public static let gibibyte: UInt64 = 1 << 30

    public let id: String
    public let name: String
    public let shortName: String
    public let summary: String
    public let distribution: ModelDistribution
    public let model: ModelFile
    public let projector: ModelFile
    public let alias: String
    public let minimumMemoryBytes: UInt64
    public let recommendedMemoryBytes: UInt64

    public init(
        id: String? = nil,
        name: String,
        shortName: String? = nil,
        summary: String = "",
        distribution: ModelDistribution,
        model: ModelFile,
        projector: ModelFile,
        alias: String,
        minimumMemoryBytes: UInt64 = 16 * ModelRelease.gibibyte,
        recommendedMemoryBytes: UInt64 = 16 * ModelRelease.gibibyte
    ) {
        self.id = id ?? "\(alias)-\(model.name)"
        self.name = name
        self.shortName = shortName ?? name
        self.summary = summary
        self.distribution = distribution
        self.model = model
        self.projector = projector
        self.alias = alias
        self.minimumMemoryBytes = minimumMemoryBytes
        self.recommendedMemoryBytes = recommendedMemoryBytes
    }

    public static let decider27BProjector = ModelFile(
        name: "mmproj-pplx-decider-v1.3-BF16.gguf",
        size: 931_146_272,
        sha256: "216f5a1232e0ec97cb277e08ede1d5088d024a8fa1700b0c94c70e4bc062d7bf"
    )

    public static let clef2Projector = ModelFile(
        name: "mmproj-clef-2-BF16.gguf",
        size: 902_822_400,
        sha256: "269aec04f9be9de662c1048dd8aca73eec2daccdc6f867391b82f49b95f06271"
    )

    public static let deciderFlash = ModelRelease(
        id: "pplx-decider-flash-v1.3-q8_0",
        name: "Decider Flash v1.3",
        shortName: "Flash v1.3",
        summary: "Fast 4B model for every Apple silicon Mac",
        distribution: .huggingFace(
            HuggingFaceSource(
                uncheckedRepo: "py-model/pplx-decider-flash-v1.3-GGUF",
                revision: "044f697fd26df82d81500529310ddbca5177b5d2"
            )
        ),
        model: ModelFile(
            name: "pplx-decider-flash-v1.3-Q8_0.gguf",
            size: 5_157_833_856,
            sha256: "a0c9fcc1b65fdc0fb3c8c24a674b4d53f817554862673c640c7c56e2369d3293"
        ),
        projector: ModelFile(
            name: "mmproj-pplx-decider-flash-v1.3-BF16.gguf",
            size: 675_569_280,
            sha256: "7d08d2bf2d4f177e13c642db060af0aede90d0d94939aab150b6b617d41c54f6"
        ),
        alias: "pplx-decider-flash-v1.3",
        minimumMemoryBytes: 8 * gibibyte,
        recommendedMemoryBytes: 16 * gibibyte
    )

    public static let decider27BQ4 = ModelRelease(
        id: "pplx-decider-v1.3-q4_k_m",
        name: "Decider 27B v1.3 (Q4_K_M)",
        shortName: "27B Q4_K_M",
        summary: "Flagship 27B model, 4-bit quantized for 32 GB+ Macs",
        distribution: .localOnly(folderName: "pplx-decider-v1.3-GGUF"),
        model: ModelFile(
            name: "pplx-decider-v1.3-Q4_K_M.gguf",
            size: 16_742_039_776,
            sha256: "0c5daad7946c86ec6eb5d7ea3901ab04b978ceefa1b541c9ab1695905a777f65"
        ),
        projector: decider27BProjector,
        alias: "pplx-decider-v1.3",
        minimumMemoryBytes: 24 * gibibyte,
        recommendedMemoryBytes: 32 * gibibyte
    )

    public static let decider27BQ8 = ModelRelease(
        id: "pplx-decider-v1.3-q8_0",
        name: "Decider 27B v1.3 (Q8_0)",
        shortName: "27B Q8_0",
        summary: "Flagship 27B model, near-lossless 8-bit for 48 GB+ Macs",
        distribution: .localOnly(folderName: "pplx-decider-v1.3-GGUF"),
        model: ModelFile(
            name: "pplx-decider-v1.3-Q8_0.gguf",
            size: 28_595_761_376,
            sha256: "0b605bf6366d7978c88a2a229c224d09d5789cac02954d1a7a3aed3c8d75790f"
        ),
        projector: decider27BProjector,
        alias: "pplx-decider-v1.3",
        minimumMemoryBytes: 48 * gibibyte,
        recommendedMemoryBytes: 64 * gibibyte
    )

    public static let clef2Q4 = ModelRelease(
        id: "clef-2-q4_k_m",
        name: "Clef 2 (Q4_K_M)",
        shortName: "Clef 2 Q4_K_M",
        summary: "Cloudflare’s local model with 4-bit experts for 36 GB+ Macs",
        distribution: .huggingFace(
            HuggingFaceSource(
                uncheckedRepo: "py-model/clef-2-GGUF",
                revision: "e48b373cdbf26e2e6fb7cfa4b3345d88b3fb6238"
            )
        ),
        model: ModelFile(
            name: "clef-2-Q4_K_M.gguf",
            size: 33_077_116_128,
            sha256: "2c5e24153b23bf31a084a54da0fb287312004aee63288298d8ee616d59266d30"
        ),
        projector: clef2Projector,
        alias: "clef-2",
        minimumMemoryBytes: 36 * gibibyte,
        recommendedMemoryBytes: 48 * gibibyte
    )

    public static let clef2Q8 = ModelRelease(
        id: "clef-2-q8_0",
        name: "Clef 2 (Q8_0)",
        shortName: "Clef 2 Q8_0",
        summary: "Cloudflare’s local model with 8-bit experts for 64 GB+ Macs",
        distribution: .localOnly(folderName: "clef-2-GGUF"),
        model: ModelFile(
            name: "clef-2-Q8_0.gguf",
            size: 49_183_243_488,
            sha256: "231a16875fe6f1c49f299dd26fdf258a539eaeac492b90396b4f1fdc7eda3168"
        ),
        projector: clef2Projector,
        alias: "clef-2",
        minimumMemoryBytes: 64 * gibibyte,
        recommendedMemoryBytes: 64 * gibibyte
    )

    public static let catalog: [ModelRelease] = [
        .deciderFlash,
        .decider27BQ4,
        .decider27BQ8,
        .clef2Q4,
        .clef2Q8,
    ]

    public var isDownloadable: Bool {
        distribution.hostedSource != nil
    }

    public var minimumMemoryLabel: String {
        let gigabytes = minimumMemoryBytes / Self.gibibyte
        return "\(gigabytes) GB"
    }

    public var files: [ModelFile] { [model, projector] }

    public var downloadSize: Int64 { model.size + projector.size }

    public func memoryFit(forPhysicalMemory bytes: UInt64) -> MemoryFit {
        if bytes >= recommendedMemoryBytes { return .recommended }
        if bytes >= minimumMemoryBytes { return .supported }
        return .insufficient
    }

    public static let earlierRuntimeSizes: Set<RuntimeSizes> = [
        RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768),
    ]

    public static let verdictChosenRuntimeSizes: Set<RuntimeSizes> = Set(
        catalog.flatMap { $0.runtimeTiers.all.map(\.sizes) }
    ).union(earlierRuntimeSizes)

    public func runtimeDefaults(forPhysicalMemory bytes: UInt64) -> ModelRuntimeDefaults {
        runtimeTiers.defaults(forPhysicalMemory: bytes)
    }

    public func runtimeDefaults(forPhysicalMemory bytes: UInt64, below outOfMemory: RuntimeSizes?) -> ModelRuntimeDefaults {
        let defaults = runtimeDefaults(forPhysicalMemory: bytes)
        guard let outOfMemory, !defaults.sizes.isSmaller(than: outOfMemory) else { return defaults }
        return smallerRuntime(than: outOfMemory) ?? defaults
    }

    var runtimeTiers: RuntimeTiers {
        if id == Self.clef2Q4.id || id == Self.clef2Q8.id {
            let wideFrom: UInt64 = id == Self.clef2Q4.id ? 64 : 96
            return RuntimeTiers(
                below: [(wideFrom, ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384))],
                otherwise: ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 1, batchSize: 32_768)
            )
        }
        let small = ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0)
        let wide = ModelRuntimeDefaults(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536, kvCacheType: .f16)
        if minimumMemoryBytes >= 48 * Self.gibibyte {
            return RuntimeTiers(
                below: [(64, small), (96, ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 1, batchSize: 32_768, kvCacheType: .f16))],
                otherwise: wide
            )
        }
        if minimumMemoryBytes >= 24 * Self.gibibyte {
            return RuntimeTiers(
                below: [(48, small), (96, ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .f16))],
                otherwise: wide
            )
        }
        return RuntimeTiers(
            below: [(16, small), (24, ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .q8_0))],
            otherwise: ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16)
        )
    }

    public func smallerRuntime(than sizes: RuntimeSizes) -> ModelRuntimeDefaults? {
        runtimeTiers.all
            .filter { $0.sizes.isSmaller(than: sizes) }
            .max { $0.sizes.isSmaller(than: $1.sizes) }
    }

    public func folder(in root: URL) -> URL {
        root.appending(path: distribution.folderName)
    }

    public func location(of file: ModelFile, in root: URL) -> URL {
        folder(in: root).appending(path: file.name)
    }

    public func apply(to config: inout ServerConfig, root: URL) {
        apply(to: &config, folder: folder(in: root))
    }

    public func apply(to config: inout ServerConfig, folder: URL) {
        config.modelPath = folder.appending(path: model.name).path(percentEncoded: false)
        config.mmprojPath = folder.appending(path: projector.name).path(percentEncoded: false)
        config.modelAlias = alias
    }

    public func applyRuntimeDefaults(to config: inout ServerConfig, physicalMemory: UInt64) {
        let defaults = runtimeDefaults(forPhysicalMemory: physicalMemory)
        config.contextSize = defaults.contextSize
        config.parallelSlots = defaults.parallelSlots
        config.batchSize = defaults.batchSize
        config.kvCacheType = defaults.kvCacheType
    }
}
