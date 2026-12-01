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

    public static func parse(_ text: String) -> [LogLine] {
        var lines: [LogLine] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(raw)
            guard !line.trimmed.isEmpty else { continue }
            lines.append(parseLine(line, id: lines.count))
        }
        return lines
    }

    private static func parseLine(_ line: String, id: Int) -> LogLine {
        guard let match = line.wholeMatch(of: /(\d+\.\d+\.\d+\.\d+) ([DIWE]) (?:([a-z]{2,4}) {2,})?(.*)/) else {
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
