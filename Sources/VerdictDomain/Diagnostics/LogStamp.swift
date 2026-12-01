import Foundation

public struct LogStamp: Equatable, Sendable {
    public let fileNumber: UInt64
    public let size: UInt64
    public let modified: Date?

    public init(fileNumber: UInt64, size: UInt64, modified: Date?) {
        self.fileNumber = fileNumber
        self.size = size
        self.modified = modified
    }
}
