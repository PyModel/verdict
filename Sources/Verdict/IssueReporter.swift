import Foundation
import Observation
import VerdictCore

@MainActor
@Observable
final class IssueReporter {
    static let windowID = "report-issue"
    private static let seenKey = "crashReportsSeenUntil"
    private static let sendsKey = "sendsCrashReports"

    var kind = IssueKind.bug
    private(set) var crashes: [CrashReport] = []

    var sendsCrashReports = UserDefaults.standard.bool(forKey: IssueReporter.sendsKey) {
        didSet { UserDefaults.standard.set(sendsCrashReports, forKey: Self.sendsKey) }
    }

    @ObservationIgnored private let telemetry = CrashTelemetry()

    func start(kind: IssueKind) {
        self.kind = kind
    }

    func needsCrashPrompt() async -> Bool {
        guard let cutoff = UserDefaults.standard.object(forKey: Self.seenKey) as? Date else {
            UserDefaults.standard.set(Date.now, forKey: Self.seenKey)
            return false
        }
        let found = await Task.detached { CrashReport.find(after: cutoff) }.value
        guard !found.isEmpty else { return false }
        guard sendsCrashReports else {
            crashes = found
            kind = .crash
            return true
        }
        var unsent: [CrashReport] = []
        for crash in found {
            do {
                _ = try await telemetry.send(crash)
            } catch {
                unsent.append(crash)
            }
        }
        crashes = found
        markCrashesSeen()
        guard !unsent.isEmpty else { return false }
        crashes = unsent
        kind = .crash
        return true
    }

    func send(_ crash: CrashReport) async throws -> URL? {
        let issue = try await telemetry.send(crash)
        markCrashesSeen()
        return issue
    }

    func markCrashesSeen() {
        let newest = crashes.map(\.modified).max() ?? .now
        UserDefaults.standard.set(newest, forKey: Self.seenKey)
        crashes = []
    }
}
