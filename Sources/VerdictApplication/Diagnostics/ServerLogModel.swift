import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ServerLogModel {
    public enum State: Equatable, Sendable {
        case loaded([LogLine])
        case unavailable(String)
    }

    public private(set) var state: State = .loaded([])
    public var search = ""
    public var level = LogLevelFilter.all
    public var follows = true

    @ObservationIgnored private let reader: any LogReader
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private var stamp: LogStamp?

    public init(reader: any LogReader, pollInterval: Duration = .seconds(2)) {
        self.reader = reader
        self.pollInterval = pollInterval
    }

    public var lines: [LogLine] {
        if case .loaded(let lines) = state { lines } else { [] }
    }

    public var error: String? {
        if case .unavailable(let message) = state { message } else { nil }
    }

    public var shownLines: [LogLine] {
        lines.filter { line in
            level.includes(line) && (search.isEmpty || line.message.localizedCaseInsensitiveContains(search))
        }
    }

    public var warningCount: Int {
        lines.count { $0.level == .warning }
    }

    public var errorCount: Int {
        lines.count { $0.level == .error }
    }

    public func visibleLogText() -> String {
        shownLines.map(\.message).joined(separator: "\n")
    }

    public func reload(repeating: Bool) async {
        let reader = reader
        repeat {
            let previous = stamp
            do {
                if let update = try await Task.detached(operation: { try reader.readLinesIfChanged(since: previous) }).value {
                    stamp = update.stamp
                    state = .loaded(update.lines)
                }
            } catch {
                stamp = nil
                state = .unavailable("Verdict has not written \(reader.displayPath) yet.")
            }
            guard repeating else { return }
            try? await Task.sleep(for: pollInterval)
        } while !Task.isCancelled
    }
}
