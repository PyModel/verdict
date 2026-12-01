import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class IssueReporter {
    static let seenKey = "crashReportsSeenUntil"
    static let sendsKey = "sendsCrashReports"

    public var kind = IssueKind.bug
    public private(set) var crashes: [CrashReport] = []
    @ObservationIgnored private var pendingSeenCutoff: Date?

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

    public func processNewCrashes() async throws -> Bool {
        guard let cutoff = preferences.date(forKey: Self.seenKey) else {
            preferences.set(now(), forKey: Self.seenKey)
            return false
        }
        let found = try await Self.findReports(using: crashStore, after: cutoff)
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
        let newest = found.map(\.modified).max()
        guard !unsent.isEmpty else {
            markSeen(through: newest)
            return false
        }
        crashes = unsent
        pendingSeenCutoff = newest
        kind = .crash
        return true
    }

    public func send(_ crash: CrashReport) async throws -> URL? {
        let issue = try await telemetry.send(crash)
        markCrashesSeen()
        return issue
    }

    public func markCrashesSeen() {
        markSeen(through: [pendingSeenCutoff, crashes.map(\.modified).max()].compactMap(\.self).max())
    }

    private func markSeen(through date: Date?) {
        preferences.set(date ?? now(), forKey: Self.seenKey)
        crashes = []
        pendingSeenCutoff = nil
    }

    @concurrent
    private nonisolated static func findReports(using store: any CrashReportStore, after cutoff: Date) async throws -> [CrashReport] {
        try store.findReports(after: cutoff)
    }
}
