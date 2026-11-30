import Foundation

/// Settings for the bundled llama-server, stored as JSON in Application Support.
public struct ServerConfig: Codable, Equatable, Sendable {
    /// The server only ever binds to loopback, so the API stays private to this Mac.
    public static let host = "127.0.0.1"

    public var port: Int
    public var modelPath: String
    /// The vision projector. Without it, Verdict serves text only.
    public var mmprojPath: String?
    /// Name the server reports in the `model` field of each response.
    public var modelAlias: String
    public var contextSize: Int
    public var parallelSlots: Int
    /// A question is read in one batch, so this caps the longest prompt (state, images and question).
    public var batchSize: Int

    public init(
        port: Int = 8012,
        modelPath: String,
        mmprojPath: String?,
        modelAlias: String = "pplx-decider-flash-v1.3",
        contextSize: Int = 65_536,
        parallelSlots: Int = 2,
        batchSize: Int = 32_768
    ) {
        self.port = port
        self.modelPath = modelPath
        self.mmprojPath = mmprojPath
        self.modelAlias = modelAlias
        self.contextSize = contextSize
        self.parallelSlots = parallelSlots
        self.batchSize = batchSize
    }

    public static var defaultValue: ServerConfig {
        let folder = URL.homeDirectory.appending(path: "models/gguf/pplx-decider-flash-v1.3-GGUF")
        return ServerConfig(
            modelPath: folder.appending(path: "pplx-decider-flash-v1.3-Q8_0.gguf").path(percentEncoded: false),
            mmprojPath: folder.appending(path: "mmproj-pplx-decider-flash-v1.3-BF16.gguf").path(percentEncoded: false)
        )
    }

    public static let fileURL = URL.applicationSupportDirectory.appending(path: "Verdict/config.json")

    /// Reads the config file, writing the defaults first when there is none.
    /// An unreadable file throws instead of being overwritten, so a hand edit is never lost.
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

    /// Command-line arguments for llama-server.
    public var serverArguments: [String] {
        var arguments = [
            "--model", modelPath,
            "--host", Self.host,
            "--port", String(port),
            "--alias", modelAlias,
            "--n-gpu-layers", "99",
            "--parallel", String(parallelSlots),
            "--ctx-size", String(contextSize),
            "--batch-size", String(batchSize),
            "--ubatch-size", String(batchSize),
        ]
        if let mmprojPath {
            arguments += ["--mmproj", mmprojPath]
        }
        return arguments
    }

    public var decisionsURL: URL { endpoint("/v1/decisions") }

    public var healthURL: URL { endpoint("/health") }

    private func endpoint(_ path: String) -> URL {
        guard let url = URL(string: "http://\(Self.host):\(port)\(path)") else {
            preconditionFailure("Invalid port \(port)")
        }
        return url
    }
}
