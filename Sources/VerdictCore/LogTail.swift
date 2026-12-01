import Foundation

public enum LogTail {
    public static let defaultLimit = 256_000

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

    public static func linesIfChanged(_ url: URL, since previous: LogStamp?, limit: Int = defaultLimit) throws -> (stamp: LogStamp, lines: [LogLine])? {
        let stamp = try LogStamp(of: url)
        guard stamp != previous else { return nil }
        return (stamp, try lines(of: url, limit: limit))
    }
}
