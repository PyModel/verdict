import Foundation
import VerdictDomain

public struct FileLogReader: LogReader {
    public static let defaultLimit = 256_000

    public let fileURL: URL

    public init(fileURL: URL = AppPaths.standard.serverLogURL) {
        self.fileURL = fileURL
    }

    public var displayPath: String {
        fileURL.path(percentEncoded: false)
    }

    public func readLinesIfChanged(since previous: LogStamp?, limit: Int = defaultLimit) throws -> LogReadResult? {
        let stamp = try Self.stamp(of: fileURL)
        guard stamp != previous else { return nil }
        return LogReadResult(stamp: stamp, lines: try Self.lines(of: fileURL, limit: limit))
    }

    public static func stamp(of url: URL) throws -> LogStamp {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return LogStamp(
            fileNumber: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
            size: (attributes[.size] as? NSNumber)?.uint64Value ?? 0,
            modified: attributes[.modificationDate] as? Date
        )
    }

    public static func lines(of url: URL, limit: Int = defaultLimit) throws -> [LogLine] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        let start = size > UInt64(limit) ? size - UInt64(limit) : 0
        try handle.seek(toOffset: start)
        let data = try handle.readToEnd() ?? Data()
        guard start > 0, let firstBreak = data.firstIndex(of: 0x0A) else {
            return LogLine.parse(data, startingAt: Int(start))
        }
        let skipped = data.index(after: firstBreak)
        return LogLine.parse(data[skipped...], startingAt: Int(start) + (skipped - data.startIndex))
    }
}
