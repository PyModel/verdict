import Foundation
import VerdictDomain

public struct FileServerConfigStore: ServerConfigStore {
    public let fileURL: URL
    public let defaultConfig: ServerConfig

    public init(fileURL: URL, defaultConfig: ServerConfig) {
        self.fileURL = fileURL
        self.defaultConfig = defaultConfig
    }

    public func load() throws -> StoredServerConfig {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            try save(defaultConfig)
            return StoredServerConfig(config: defaultConfig)
        }
        return try ServerConfig.decodeStored(from: Data(contentsOf: fileURL))
    }

    public func save(_ config: ServerConfig) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: fileURL, options: .atomic)
    }
}
