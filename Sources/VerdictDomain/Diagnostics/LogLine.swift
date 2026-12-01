import Foundation

public struct LogLine: Identifiable, Equatable, Sendable {
    public enum Level: String, Sendable, CaseIterable {
        case debug = "D"
        case info = "I"
        case warning = "W"
        case error = "E"
    }

    public let id: Int
    public let time: String?
    public let level: Level?
    public let source: String?
    public let message: String

    public init(id: Int, time: String?, level: Level?, source: String?, message: String) {
        self.id = id
        self.time = time
        self.level = level
        self.source = source
        self.message = message
    }

    public static func parse(_ data: Data, startingAt offset: Int = 0) -> [LogLine] {
        var lines: [LogLine] = []
        var lineStart = data.startIndex
        while lineStart < data.endIndex {
            let lineEnd = data[lineStart...].firstIndex(of: 0x0A) ?? data.endIndex
            let line = String(decoding: data[lineStart..<lineEnd], as: UTF8.self)
            if !line.trimmed.isEmpty {
                lines.append(parseLine(line, id: offset + (lineStart - data.startIndex)))
            }
            lineStart = lineEnd == data.endIndex ? lineEnd : data.index(after: lineEnd)
        }
        return lines
    }

    private static func parseLine(_ line: String, id: Int) -> LogLine {
        guard let match = line.wholeMatch(of: /(\d+\.\d+\.\d+\.\d+) ([DIWE]) (?:([a-z]{2,4})(?: {2,}| (?=[^ ]{1,12}:)))?(.*)/) else {
            return LogLine(id: id, time: nil, level: nil, source: nil, message: line)
        }
        return LogLine(
            id: id,
            time: String(match.1),
            level: Level(rawValue: String(match.2)),
            source: match.3.map(String.init),
            message: String(match.4).trimmed
        )
    }
}
