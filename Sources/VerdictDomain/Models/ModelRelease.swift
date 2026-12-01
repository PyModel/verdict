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

    public init?(repo: String, revision: String) {
        let trimmedRepo = repo.trimmed
        let trimmedRevision = revision.trimmed
        guard !trimmedRepo.isEmpty, !trimmedRevision.isEmpty else { return nil }
        self.repo = trimmedRepo
        self.revision = trimmedRevision
    }

    init(uncheckedRepo repo: String, revision: String) {
        self.repo = repo
        self.revision = revision
    }

    public var folderName: String {
        repo.split(separator: "/").last.map(String.init) ?? repo
    }

    public func downloadURL(for file: ModelFile) -> URL {
        var url = URL(string: "https://huggingface.co")!
        for part in repo.split(separator: "/") {
            url.append(component: String(part))
        }
        url.append(component: "resolve")
        url.append(component: revision)
        url.append(component: file.name)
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

    public static let catalog: [ModelRelease] = [
        .deciderFlash,
        .decider27BQ4,
        .decider27BQ8,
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

    public func runtimeDefaults(forPhysicalMemory bytes: UInt64) -> ModelRuntimeDefaults {
        if minimumMemoryBytes >= 48 * Self.gibibyte {
            if bytes < 64 * Self.gibibyte {
                return ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0)
            }
            if bytes < 96 * Self.gibibyte {
                return ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 1, batchSize: 32_768, kvCacheType: .f16)
            }
            return ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16)
        }
        if minimumMemoryBytes >= 24 * Self.gibibyte {
            if bytes < 48 * Self.gibibyte {
                return ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0)
            }
            if bytes < 96 * Self.gibibyte {
                return ModelRuntimeDefaults(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384, kvCacheType: .f16)
            }
            return ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16)
        }
        if bytes < 16 * Self.gibibyte {
            return ModelRuntimeDefaults(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384, kvCacheType: .q8_0)
        }
        return ModelRuntimeDefaults(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768, kvCacheType: .f16)
    }

    public func folder(in root: URL) -> URL {
        root.appending(path: distribution.folderName)
    }

    public func location(of file: ModelFile, in root: URL) -> URL {
        folder(in: root).appending(path: file.name)
    }

    public func matches(config: ServerConfig, root: URL) -> Bool {
        let configured = URL(filePath: config.modelPath).standardizedFileURL.path(percentEncoded: false)
        let expected = location(of: model, in: root).standardizedFileURL.path(percentEncoded: false)
        return configured == expected
    }

    public static func matching(config: ServerConfig, root: URL, in releases: [ModelRelease] = catalog) -> ModelRelease? {
        releases.first { $0.matches(config: config, root: root) }
    }

    public func apply(to config: inout ServerConfig, root: URL) {
        config.modelPath = location(of: model, in: root).path(percentEncoded: false)
        config.mmprojPath = location(of: projector, in: root).path(percentEncoded: false)
        config.modelAlias = alias
    }

    public func applyRuntimeDefaults(to config: inout ServerConfig, physicalMemory: UInt64) {
        let defaults = runtimeDefaults(forPhysicalMemory: physicalMemory)
        config.contextSize = defaults.contextSize
        config.parallelSlots = defaults.parallelSlots
        config.batchSize = defaults.batchSize
        config.kvCacheType = defaults.kvCacheType
    }

    public static func preferredProjector(among candidates: [URL]) -> URL? {
        let projectors = candidates
            .filter {
                let name = $0.lastPathComponent.lowercased()
                return name.hasPrefix("mmproj") && name.hasSuffix(".gguf")
            }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return projectors.first { $0.lastPathComponent.localizedCaseInsensitiveContains("bf16") }
            ?? projectors.first { $0.lastPathComponent.localizedCaseInsensitiveContains("f16") }
            ?? projectors.first
    }

    public static func inferredAlias(from modelURL: URL) -> String {
        let stem = modelURL.deletingPathExtension().lastPathComponent
        let parts = stem.split(separator: "-")
        guard parts.count > 1, let suffix = parts.last else { return stem }
        let upper = suffix.uppercased()
        let isQuantSuffix = upper.hasPrefix("Q") || upper.hasPrefix("IQ") || upper == "BF16" || upper == "F16" || upper == "F32"
        if isQuantSuffix {
            return parts.dropLast().joined(separator: "-")
        }
        return stem
    }
}
