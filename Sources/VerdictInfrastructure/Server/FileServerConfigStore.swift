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
        _ = try write(config, replacing: nil)
    }

    public func save(_ config: ServerConfig, replacing expected: ServerConfig) throws -> Bool {
        try write(config, replacing: expected)
    }

    private func write(_ config: ServerConfig, replacing expected: ServerConfig?) throws -> Bool {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        var coordinationError: NSError?
        var result: Result<Bool, any Error>?
        NSFileCoordinator().coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinationError) { url in
            result = Result {
                if let expected {
                    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
                          try ServerConfig.decodeStored(from: Data(contentsOf: url)).config == expected else { return false }
                }
                try data.write(to: url, options: .atomic)
                return true
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        return try result.get()
    }
}
