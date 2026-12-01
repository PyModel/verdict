import Foundation
import VerdictDomain

public struct FileUsageStore: UsageStore {
    public let storedURL: URL

    public init(storedURL: URL = AppPaths.standard.usageURL) {
        self.storedURL = storedURL
    }

    public var hasStoredReport: Bool {
        FileManager.default.fileExists(atPath: storedURL.path(percentEncoded: false))
    }

    public func load() throws -> UsageReport {
        try UsageReport.decode(Data(contentsOf: storedURL))
    }

    public func importFile(from source: URL) throws -> UsageReport {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: source)
        let report = try UsageReport.decode(data)
        try FileManager.default.createDirectory(at: storedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: storedURL, options: .atomic)
        return report
    }
}
