import Foundation

public struct RequestLogReadResult: Equatable, Sendable {
    public let stamp: LogStamp
    public let requests: [AgentRequest]

    public init(stamp: LogStamp, requests: [AgentRequest]) {
        self.stamp = stamp
        self.requests = requests
    }
}

public protocol RequestLogReader: Sendable {
    func readRequestsIfChanged(since previous: LogStamp?) throws -> RequestLogReadResult?
    func clearRequests() throws
}

public struct LogReadResult: Equatable, Sendable {
    public let stamp: LogStamp
    public let lines: [LogLine]

    public init(stamp: LogStamp, lines: [LogLine]) {
        self.stamp = stamp
        self.lines = lines
    }
}

public enum LogReadError: Error, Equatable, Sendable {
    case notWrittenYet
}

public protocol LogReader: Sendable {
    var displayPath: String { get }
    var byteLimit: Int { get }
    func readLinesIfChanged(since previous: LogStamp?) throws -> LogReadResult?
}

public protocol CrashReportStore: Sendable {
    func findReports(after cutoff: Date?) throws -> [CrashReport]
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
