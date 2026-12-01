import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class IssueReporter {
    public static let windowID = "report-issue"
    public static let seenKey = "crashReportsSeenUntil"
    public static let sendsKey = "sendsCrashReports"

    public var kind = IssueKind.bug
    public private(set) var crashes: [CrashReport] = []

    public var sendsCrashReports: Bool {
        didSet {
            preferences.set(sendsCrashReports, forKey: Self.sendsKey)
        }
    }

    @ObservationIgnored private let crashStore: any CrashReportStore
    @ObservationIgnored private let telemetry: any CrashTelemetryGateway
    @ObservationIgnored private let preferences: any PreferencesStore
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(
        crashStore: any CrashReportStore,
        telemetry: any CrashTelemetryGateway,
        preferences: any PreferencesStore,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.crashStore = crashStore
        self.telemetry = telemetry
        self.preferences = preferences
        self.now = now
        self.sendsCrashReports = preferences.bool(forKey: Self.sendsKey)
    }

    public func start(kind: IssueKind) {
        self.kind = kind
    }

    public func needsCrashPrompt() async -> Bool {
        guard let cutoff = preferences.date(forKey: Self.seenKey) else {
            preferences.set(now(), forKey: Self.seenKey)
            return false
        }
        let found = await Self.findReports(using: crashStore, after: cutoff)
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

    public func send(_ crash: CrashReport) async throws -> URL? {
        let issue = try await telemetry.send(crash)
        markCrashesSeen()
        return issue
    }

    public func markCrashesSeen() {
        let newest = crashes.map(\.modified).max() ?? now()
        preferences.set(newest, forKey: Self.seenKey)
        crashes = []
    }

    @concurrent
    private nonisolated static func findReports(using store: any CrashReportStore, after cutoff: Date) async -> [CrashReport] {
        store.findReports(after: cutoff)
    }
}
