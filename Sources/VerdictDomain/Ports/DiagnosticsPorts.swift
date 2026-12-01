import Foundation

public protocol UsageStore: Sendable {
    var hasStoredReport: Bool { get }
    func load() throws -> UsageReport
    func importFile(from source: URL) throws -> UsageReport
}

public struct LogReadResult: Equatable, Sendable {
    public let stamp: LogStamp
    public let lines: [LogLine]

    public init(stamp: LogStamp, lines: [LogLine]) {
        self.stamp = stamp
        self.lines = lines
    }
}

public protocol LogReader: Sendable {
    var displayPath: String { get }
    func readLinesIfChanged(since previous: LogStamp?, limit: Int) throws -> LogReadResult?
}

public extension LogReader {
    func readLinesIfChanged(since previous: LogStamp?) throws -> LogReadResult? {
        try readLinesIfChanged(since: previous, limit: 256_000)
    }
}

public protocol CrashReportStore: Sendable {
    func findReports(after cutoff: Date?) -> [CrashReport]
}

public protocol CrashTelemetryGateway: Sendable {
    func send(_ report: CrashReport) async throws -> URL?
}

public protocol PreferencesStore: Sendable {
    func bool(forKey key: String) -> Bool
    func set(_ value: Bool, forKey key: String)
    func date(forKey key: String) -> Date?
    func set(_ value: Date?, forKey key: String)
    func string(forKey key: String) -> String?
    func set(_ value: String?, forKey key: String)
}
