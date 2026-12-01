import Foundation

public struct ServerConfig: Codable, Equatable, Sendable {
    public static let loopbackHost = "127.0.0.1"
    public static let allInterfacesHost = "0.0.0.0"

    public var port: ServerPort
    public var modelPath: String
    public var mmprojPath: String?
    public var modelAlias: String
    public var contextSize: Int
    public var parallelSlots: Int
    public var batchSize: Int
    public var kvCacheType: KVCacheType
    public var shareOnNetwork: Bool
    public var networkAuth: NetworkAuth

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
        networkAuth: NetworkAuth = .none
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
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        port = ServerPort(rawValue: try container.decode(Int.self, forKey: .port)) ?? .default
        modelPath = try container.decode(String.self, forKey: .modelPath)
        mmprojPath = try container.decodeIfPresent(String.self, forKey: .mmprojPath)
        modelAlias = try container.decode(String.self, forKey: .modelAlias)
        contextSize = try container.decode(Int.self, forKey: .contextSize)
        parallelSlots = try container.decode(Int.self, forKey: .parallelSlots)
        batchSize = try container.decode(Int.self, forKey: .batchSize)
        kvCacheType = try container.decodeIfPresent(KVCacheType.self, forKey: .kvCacheType) ?? .f16
        shareOnNetwork = try container.decodeIfPresent(Bool.self, forKey: .shareOnNetwork) ?? false
        networkAuth = try container.decodeIfPresent(NetworkAuth.self, forKey: .networkAuth) ?? .none
    }

    public static func defaultConfig(modelsRoot: URL, physicalMemory: UInt64) -> ServerConfig {
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        ModelRelease.deciderFlash.apply(to: &config, root: modelsRoot)
        ModelRelease.deciderFlash.applyRuntimeDefaults(to: &config, physicalMemory: physicalMemory)
        return config
    }

    public static func decodeStored(from data: Data) throws -> StoredServerConfig {
        struct StoredPort: Decodable { let port: Int }
        let storedPort = try JSONDecoder().decode(StoredPort.self, from: data).port
        let config = try JSONDecoder().decode(ServerConfig.self, from: data)
        let repairs = ServerPort(rawValue: storedPort) == nil
            ? ["config.json asks for port \(storedPort), outside \(ServerPort.allowed.lowerBound)–\(ServerPort.allowed.upperBound). Verdict uses \(config.port) until you choose another port."]
            : []
        return StoredServerConfig(config: config, repairs: repairs)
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
        ].joined(separator: "\n")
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
