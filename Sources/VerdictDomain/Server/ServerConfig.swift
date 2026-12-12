import Foundation

public struct ServerConfig: Codable, Equatable, Sendable {
    public static let loopbackHost = "127.0.0.1"
    public static let allInterfacesHost = "0.0.0.0"

    public var port: ServerPort
    public var modelPath: String {
        didSet {
            if modelPath != oldValue { outOfMemoryRuntime = nil }
        }
    }
    public var mmprojPath: String?
    public var modelAlias: String
    public var contextSize: Int
    public var parallelSlots: Int
    public var batchSize: Int
    public var kvCacheType: KVCacheType
    public var shareOnNetwork: Bool
    public var networkAuth: NetworkAuth
    public var runtimeTuning: RuntimeTuning
    public var idleSleepMinutes: Int

    private struct MemoryFailure: Codable, Equatable, Sendable {
        let modelPath: String
        let sizes: RuntimeSizes
    }

    private var outOfMemoryRuntime: MemoryFailure?

    public var failedRuntimeSizes: RuntimeSizes? {
        outOfMemoryRuntime?.sizes
    }

    public mutating func recordOutOfMemory() {
        outOfMemoryRuntime = MemoryFailure(modelPath: modelPath, sizes: runtimeSizes)
    }

    public static let defaultIdleSleepMinutes = 15
    public static let idleSleepChoices = [0, 5, 15, 30, 60]

    public init(
        port: ServerPort = .default,
        modelPath: String,
        mmprojPath: String?,
        modelAlias: String = ModelRelease.deciderFlash.alias,
        contextSize: Int = 65_536,
        parallelSlots: Int = 2,
        batchSize: Int = 32_768,
        kvCacheType: KVCacheType = .f16,
        shareOnNetwork: Bool = false,
        networkAuth: NetworkAuth = .none,
        runtimeTuning: RuntimeTuning = .automatic,
        idleSleepMinutes: Int = ServerConfig.defaultIdleSleepMinutes
    ) {
        self.port = port
        self.modelPath = modelPath
        self.mmprojPath = mmprojPath
        self.modelAlias = modelAlias
        self.contextSize = contextSize
        self.parallelSlots = parallelSlots
        self.batchSize = batchSize
        self.kvCacheType = kvCacheType
        self.shareOnNetwork = shareOnNetwork
        self.networkAuth = networkAuth
        self.runtimeTuning = runtimeTuning
        self.idleSleepMinutes = max(idleSleepMinutes, 0)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        port = ServerPort(rawValue: try container.decode(Int.self, forKey: .port)) ?? .default
        modelPath = try container.decode(String.self, forKey: .modelPath)
        mmprojPath = try container.decodeIfPresent(String.self, forKey: .mmprojPath)
        modelAlias = try container.decode(String.self, forKey: .modelAlias)
        let fallback = ServerConfig(modelPath: "", mmprojPath: nil)
        contextSize = Self.positive(try container.decode(Int.self, forKey: .contextSize)) ?? fallback.contextSize
        parallelSlots = Self.positive(try container.decode(Int.self, forKey: .parallelSlots)) ?? fallback.parallelSlots
        batchSize = Self.positive(try container.decode(Int.self, forKey: .batchSize)) ?? fallback.batchSize
        kvCacheType = (try? container.decodeIfPresent(KVCacheType.self, forKey: .kvCacheType)) ?? .f16
        shareOnNetwork = try container.decodeIfPresent(Bool.self, forKey: .shareOnNetwork) ?? false
        networkAuth = (try? container.decodeIfPresent(NetworkAuth.self, forKey: .networkAuth)) ?? .none
        runtimeTuning = (try? container.decodeIfPresent(RuntimeTuning.self, forKey: .runtimeTuning)) ?? .automatic
        let idle = (try? container.decodeIfPresent(Int.self, forKey: .idleSleepMinutes)) ?? nil
        idleSleepMinutes = idle.flatMap { $0 >= 0 ? $0 : nil } ?? Self.defaultIdleSleepMinutes
        if let failure = try? container.decode(MemoryFailure.self, forKey: .outOfMemoryRuntime),
           failure.modelPath == modelPath, ModelRelease.verdictChosenRuntimeSizes.contains(failure.sizes) {
            outOfMemoryRuntime = failure
        }
    }

    public var idleSleepSeconds: Int? {
        idleSleepMinutes > 0 ? idleSleepMinutes * 60 : nil
    }

    public var runtimeSizes: RuntimeSizes {
        get { RuntimeSizes(contextSize: contextSize, parallelSlots: parallelSlots, batchSize: batchSize) }
        set {
            contextSize = newValue.contextSize
            parallelSlots = newValue.parallelSlots
            batchSize = newValue.batchSize
        }
    }

    public func followingRecommendation(of release: ModelRelease?, physicalMemory: UInt64) -> ServerConfig {
        guard runtimeTuning == .automatic, let release, ModelRelease.verdictChosenRuntimeSizes.contains(runtimeSizes) else {
            return self
        }
        var config = self
        config.runtimeSizes = release.runtimeDefaults(forPhysicalMemory: physicalMemory, below: failedRuntimeSizes).sizes
        return config
    }

    public static func defaultConfig(modelsRoot: URL, physicalMemory: UInt64) -> ServerConfig {
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        ModelRelease.deciderFlash.apply(to: &config, root: modelsRoot)
        ModelRelease.deciderFlash.applyRuntimeDefaults(to: &config, physicalMemory: physicalMemory)
        return config
    }

    public static func decodeStored(from data: Data) throws -> StoredServerConfig {
        struct Stored: Decodable {
            enum Keys: String, CodingKey {
                case port, contextSize, parallelSlots, batchSize, kvCacheType, networkAuth, runtimeTuning, idleSleepMinutes
            }

            let port: Int
            let contextSize: Int
            let parallelSlots: Int
            let batchSize: Int
            let kvCacheType: String?
            let networkAuth: String?
            let runtimeTuning: String?
            let idleSleepMinutes: String?

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: Keys.self)
                port = try container.decode(Int.self, forKey: .port)
                contextSize = try container.decode(Int.self, forKey: .contextSize)
                parallelSlots = try container.decode(Int.self, forKey: .parallelSlots)
                batchSize = try container.decode(Int.self, forKey: .batchSize)
                kvCacheType = Self.unknownValue(KVCacheType.self, in: container, forKey: .kvCacheType)
                networkAuth = Self.unknownValue(NetworkAuth.self, in: container, forKey: .networkAuth)
                runtimeTuning = Self.unknownValue(RuntimeTuning.self, in: container, forKey: .runtimeTuning)
                idleSleepMinutes = Self.invalidMinutes(in: container)
            }

            private static func invalidMinutes(in container: KeyedDecodingContainer<Keys>) -> String? {
                guard container.contains(.idleSleepMinutes), (try? container.decodeNil(forKey: .idleSleepMinutes)) == false else { return nil }
                guard let minutes = try? container.decode(Int.self, forKey: .idleSleepMinutes) else { return "a value that is not a whole number" }
                return minutes < 0 ? String(minutes) : nil
            }

            private static func unknownValue<Value: RawRepresentable<String>>(_ type: Value.Type, in container: KeyedDecodingContainer<Keys>, forKey key: Keys) -> String? {
                guard container.contains(key), (try? container.decodeNil(forKey: key)) == false else { return nil }
                guard let raw = try? container.decode(String.self, forKey: key) else { return "a value that is not text" }
                return Value(rawValue: raw) == nil ? "\"\(raw)\"" : nil
            }
        }
        let stored = try JSONDecoder().decode(Stored.self, from: data)
        let config = try JSONDecoder().decode(ServerConfig.self, from: data)
        var repairs: [String] = []
        if ServerPort(rawValue: stored.port) == nil {
            repairs.append("config.json asks for port \(stored.port), outside \(ServerPort.allowed.lowerBound)–\(ServerPort.allowed.upperBound). Verdict uses \(config.port) until you choose another port.")
        }
        for (key, value, used) in [
            ("contextSize", stored.contextSize, config.contextSize),
            ("parallelSlots", stored.parallelSlots, config.parallelSlots),
            ("batchSize", stored.batchSize, config.batchSize),
        ] where value != used {
            repairs.append("config.json sets \(key) to \(value), which must be at least 1. Verdict uses \(used).")
        }
        if let value = stored.kvCacheType {
            repairs.append("config.json sets kvCacheType to \(value), which Verdict does not know. Verdict uses \(config.kvCacheType.rawValue).")
        }
        if let value = stored.networkAuth {
            repairs.append("config.json sets networkAuth to \(value), which Verdict does not know. Verdict uses \(config.networkAuth.rawValue).")
        }
        if let value = stored.runtimeTuning {
            repairs.append("config.json sets runtimeTuning to \(value), which Verdict does not know. Verdict uses \(config.runtimeTuning.rawValue).")
        }
        if let value = stored.idleSleepMinutes {
            repairs.append("config.json sets idleSleepMinutes to \(value), which must be 0 (never) or more minutes. Verdict uses \(config.idleSleepMinutes).")
        }
        return StoredServerConfig(config: config, repairs: repairs)
    }

    private static func positive(_ value: Int) -> Int? {
        value >= 1 ? value : nil
    }

    public var networkBinding: NetworkBinding {
        shareOnNetwork ? .shared(networkAuth) : .loopbackOnly
    }

    public var modelVariant: String? {
        GGUFFileName(path: modelPath)?.quantization
    }

    public var requiresNetworkSecret: Bool {
        networkBinding.secretKind != nil
    }

    public var baseURL: URL { loopbackEndpoint("") }

    public var decisionsURL: URL { loopbackEndpoint("/v1/decisions") }

    public var healthURL: URL { loopbackEndpoint("/health") }

    public var systemOneURL: URL { loopbackEndpoint("/v1/systemone") }

    public func networkBaseURL(hostName: String) -> URL? { endpoint("", host: hostName) }

    public func networkDecisionsURL(hostName: String) -> URL? { endpoint("/v1/decisions", host: hostName) }

    public func diagnosticSummary(state: ServerState, appVersion: String, systemVersion: String) -> String {
        let network: String = switch networkBinding {
        case .loopbackOnly: "off"
        case .shared(let auth): "on, sign-in \(auth.title)"
        }
        let kv = kvCacheType == .f16 ? "" : ", KV \(kvCacheType.title)"
        return [
            "Verdict \(appVersion)",
            "macOS \(systemVersion)",
            "Server: \(state.summary)",
            "Address: \(decisionsURL.absoluteString)",
            "Network access: \(network)",
            "Model: \(modelAlias) (\(modelVariant ?? "unknown"))",
            "Vision projector: \(mmprojPath == nil ? "none" : "configured")",
            "Context \(contextSize), parallel \(parallelSlots), batch \(batchSize)\(kv)",
            failedRuntimeSizes.map { "Ran out of GPU memory at: context \($0.contextSize), parallel \($0.parallelSlots), batch \($0.batchSize)" },
            "Sleep when idle: \(idleSleepMinutes == 0 ? "off" : "after \(idleSleepMinutes) min")",
        ].compactMap(\.self).joined(separator: "\n")
    }

    private func loopbackEndpoint(_ path: String) -> URL {
        guard let url = endpoint(path, host: Self.loopbackHost) else {
            preconditionFailure("127.0.0.1 with a port in \(ServerPort.allowed) always forms a URL")
        }
        return url
    }

    private func endpoint(_ path: String, host: String) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port.rawValue
        components.path = path
        return components.url
    }
}

public struct StoredServerConfig: Equatable, Sendable {
    public let config: ServerConfig
    public let repairs: [String]

    public init(config: ServerConfig, repairs: [String] = []) {
        self.config = config
        self.repairs = repairs
    }
}
