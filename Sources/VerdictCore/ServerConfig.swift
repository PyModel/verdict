import Foundation

public struct ServerConfig: Codable, Equatable, Sendable {
    public static let loopbackHost = "127.0.0.1"
    public static let allInterfacesHost = "0.0.0.0"

    public var port: Int
    public var modelPath: String
    public var mmprojPath: String?
    public var modelAlias: String
    public var contextSize: Int
    public var parallelSlots: Int
    public var batchSize: Int
    public var kvCacheType: KVCacheType?
    public var shareOnNetwork: Bool
    public var networkAuth: NetworkAuth

    public init(
        port: Int = 8012,
        modelPath: String,
        mmprojPath: String?,
        modelAlias: String = ModelRelease.deciderFlash.alias,
        contextSize: Int = 65_536,
        parallelSlots: Int = 2,
        batchSize: Int = 32_768,
        kvCacheType: KVCacheType? = nil,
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
        port = try container.decode(Int.self, forKey: .port)
        modelPath = try container.decode(String.self, forKey: .modelPath)
        mmprojPath = try container.decodeIfPresent(String.self, forKey: .mmprojPath)
        modelAlias = try container.decode(String.self, forKey: .modelAlias)
        contextSize = try container.decode(Int.self, forKey: .contextSize)
        parallelSlots = try container.decode(Int.self, forKey: .parallelSlots)
        batchSize = try container.decode(Int.self, forKey: .batchSize)
        kvCacheType = try container.decodeIfPresent(KVCacheType.self, forKey: .kvCacheType)
        shareOnNetwork = try container.decodeIfPresent(Bool.self, forKey: .shareOnNetwork) ?? false
        networkAuth = try container.decodeIfPresent(NetworkAuth.self, forKey: .networkAuth) ?? .none
    }

    public static var defaultValue: ServerConfig {
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        ModelRelease.deciderFlash.apply(to: &config, root: ModelRelease.modelsRoot)
        return config
    }

    public static let fileURL = URL.applicationSupportDirectory.appending(path: "Verdict/config.json")

    public static func loadOrCreate(at url: URL = fileURL) throws -> ServerConfig {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            let config = defaultValue
            try config.save(to: url)
            return config
        }
        return try JSONDecoder().decode(ServerConfig.self, from: Data(contentsOf: url))
    }

    public func save(to url: URL = fileURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    public func serverArguments(secretFile: URL) -> [String] {
        var arguments = [
            "--model", modelPath,
            "--host", shareOnNetwork ? Self.allInterfacesHost : Self.loopbackHost,
            "--port", String(port),
            "--alias", modelAlias,
            "--n-gpu-layers", "99",
            "--parallel", String(parallelSlots),
            "--ctx-size", String(contextSize),
            "--batch-size", String(batchSize),
            "--ubatch-size", String(batchSize),
        ]
        if let kvCacheType, kvCacheType != .f16 {
            arguments += [
                "--flash-attn", "on",
                "--cache-type-k", kvCacheType.rawValue,
                "--cache-type-v", kvCacheType.rawValue,
            ]
        }
        if let mmprojPath {
            arguments += ["--mmproj", mmprojPath]
        }
        if shareOnNetwork, networkAuth != .none {
            arguments += ["--api-key-file", secretFile.path(percentEncoded: false)]
        }
        return arguments
    }

    public var modelVariant: String? {
        let name = URL(filePath: modelPath).deletingPathExtension().lastPathComponent
        guard let variant = name.split(separator: "-").last, variant != Substring(name) else { return nil }
        return String(variant)
    }

    public var baseURL: URL { endpoint("") }

    public var decisionsURL: URL { endpoint("/v1/decisions") }

    public var healthURL: URL { endpoint("/health") }

    public var systemOneURL: URL { endpoint("/v1/systemone") }

    public func networkBaseURL(hostName: String) -> URL { endpoint("", host: hostName) }

    public func networkDecisionsURL(hostName: String) -> URL { endpoint("/v1/decisions", host: hostName) }

    public func diagnosticSummary(state: ServerState, appVersion: String, systemVersion: String) -> String {
        let network = shareOnNetwork ? "on, sign-in \(networkAuth.title)" : "off"
        let kv = kvCacheType.map { ", KV \($0.title)" } ?? ""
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

    private func endpoint(_ path: String, host: String = loopbackHost) -> URL {
        guard let url = URL(string: "http://\(host):\(port)\(path)") else {
            preconditionFailure("Invalid port \(port)")
        }
        return url
    }
}
