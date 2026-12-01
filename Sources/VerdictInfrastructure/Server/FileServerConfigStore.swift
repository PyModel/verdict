import Foundation
import VerdictDomain

public struct FileServerConfigStore: ServerConfigStore {
    public let fileURL: URL
    public let defaultConfig: ServerConfig

    public init(fileURL: URL = AppPaths.standard.configURL, modelsRoot: URL = AppPaths.standard.modelsRoot) {
        self.fileURL = fileURL
        self.defaultConfig = ServerConfig.defaultConfig(modelsRoot: modelsRoot)
    }

    public func loadOrCreate() throws -> ServerConfig {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            try save(defaultConfig)
            return defaultConfig
        }
        return try JSONDecoder().decode(ServerConfig.self, from: Data(contentsOf: fileURL))
    }

    public func save(_ config: ServerConfig) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: fileURL, options: .atomic)
    }
}
