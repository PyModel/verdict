import Foundation
import VerdictDomain

public struct FileLogReader: LogReader {
    public let fileURL: URL
    public let byteLimit: Int

    public init(fileURL: URL, byteLimit: Int = 256_000) {
        self.fileURL = fileURL
        self.byteLimit = byteLimit
    }

    public var displayPath: String {
        fileURL.path(percentEncoded: false)
    }

    public func readLinesIfChanged(since previous: LogStamp?) throws -> LogReadResult? {
        let stamp: LogStamp
        do {
            stamp = try Self.stamp(of: fileURL)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            throw LogReadError.notWrittenYet
        }
        guard stamp != previous else { return nil }
        return LogReadResult(stamp: stamp, lines: try Self.lines(of: fileURL, limit: byteLimit))
    }

    public static func stamp(of url: URL) throws -> LogStamp {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return LogStamp(
            fileNumber: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
            size: (attributes[.size] as? NSNumber)?.uint64Value ?? 0,
            modified: attributes[.modificationDate] as? Date
        )
    }

    public static func lines(of url: URL, limit: Int) throws -> [LogLine] {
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
