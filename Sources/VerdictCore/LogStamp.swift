import Foundation

public struct LogStamp: Equatable, Sendable {
    public let fileNumber: UInt64
    public let size: UInt64
    public let modified: Date?

    public init(of url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        fileNumber = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
        size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        modified = attributes[.modificationDate] as? Date
    }
}
