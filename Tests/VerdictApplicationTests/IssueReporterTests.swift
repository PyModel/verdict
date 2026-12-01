import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct IssueReporterTests {
    private func sampleCrash(name: String, modified: Date) -> CrashReport {
        CrashReport(
            fileName: name,
            process: "Verdict",
            version: "0.1.0 (1)",
            osVersion: "macOS 15",
            timestamp: "2026-12-01",
            modified: modified,
            exception: "EXC_BAD_ACCESS",
            termination: nil,
            frames: ["Verdict  main"],
            isVerdict: true
        )
    }

    @Test func firstLaunchSetsCutoffWithoutPrompting() async throws {
        let now = Date(timeIntervalSince1970: 1_000)
        let preferences = InMemoryPreferencesStore()
        let reporter = IssueReporter(
            crashStore: FakeCrashReportStore(reports: [sampleCrash(name: "a.ips", modified: Date(timeIntervalSince1970: 900))]),
            telemetry: FakeCrashTelemetryGateway(),
            preferences: preferences,
            now: { now }
        )

        #expect(try await !reporter.processNewCrashes())
        #expect(preferences.date(forKey: IssueReporter.seenKey) == now)
    }

    @Test func promptsWhenAutoSendIsOffAndAutoSendsWhenOn() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let crash = sampleCrash(name: "Verdict-new.ips", modified: Date(timeIntervalSince1970: 2_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        let telemetry = FakeCrashTelemetryGateway()

        let manual = IssueReporter(crashStore: FakeCrashReportStore(reports: [crash]), telemetry: telemetry, preferences: preferences)
        #expect(try await manual.processNewCrashes())
        #expect(manual.kind == .crash)
        #expect(manual.crashes == [crash])
        #expect(telemetry.sent.isEmpty)

        preferences.set(true, forKey: IssueReporter.sendsKey)
        let automatic = IssueReporter(crashStore: FakeCrashReportStore(reports: [crash]), telemetry: telemetry, preferences: preferences)
        #expect(try await !automatic.processNewCrashes())
        #expect(telemetry.sent == [crash])
        #expect(preferences.date(forKey: IssueReporter.seenKey) == crash.modified)
    }

    @Test func partialAutoSendFailurePromptsOnlyForUnsentCrashes() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let first = sampleCrash(name: "Verdict-1.ips", modified: Date(timeIntervalSince1970: 2_000))
        let second = sampleCrash(name: "Verdict-2.ips", modified: Date(timeIntervalSince1970: 3_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        preferences.set(true, forKey: IssueReporter.sendsKey)
        let telemetry = FakeCrashTelemetryGateway()
        telemetry.fail(forFileName: second.fileName)

        let reporter = IssueReporter(crashStore: FakeCrashReportStore(reports: [first, second]), telemetry: telemetry, preferences: preferences)

        #expect(try await reporter.processNewCrashes())
        #expect(telemetry.sent == [first])
        #expect(reporter.crashes == [second])
        #expect(preferences.date(forKey: IssueReporter.seenKey) == cutoff)

        reporter.markCrashesSeen()
        #expect(preferences.date(forKey: IssueReporter.seenKey) == second.modified)
    }

    @Test func anUnsentCrashSurvivesQuittingBeforeThePromptIsHandled() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let older = sampleCrash(name: "Verdict-1.ips", modified: Date(timeIntervalSince1970: 2_000))
        let newer = sampleCrash(name: "Verdict-2.ips", modified: Date(timeIntervalSince1970: 3_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        preferences.set(true, forKey: IssueReporter.sendsKey)
        let telemetry = FakeCrashTelemetryGateway()
        telemetry.fail(forFileName: older.fileName)
        let store = FakeCrashReportStore(reports: [older, newer])

        #expect(try await IssueReporter(crashStore: store, telemetry: telemetry, preferences: preferences).processNewCrashes())

        let relaunched = IssueReporter(crashStore: store, telemetry: telemetry, preferences: preferences)
        #expect(try await relaunched.processNewCrashes())
        #expect(relaunched.crashes == [older])
    }

    @Test func sendingOneOfSeveralCrashesKeepsTheOthersForTheNextReport() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let older = sampleCrash(name: "Verdict-1.ips", modified: Date(timeIntervalSince1970: 2_000))
        let newer = sampleCrash(name: "Verdict-2.ips", modified: Date(timeIntervalSince1970: 3_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        let store = FakeCrashReportStore(reports: [newer, older])
        let reporter = IssueReporter(crashStore: store, telemetry: FakeCrashTelemetryGateway(), preferences: preferences)

        #expect(try await reporter.processNewCrashes())
        #expect(reporter.crashes == [older, newer])
        _ = try await reporter.send(older)

        #expect(reporter.crashes == [newer])
        #expect(preferences.date(forKey: IssueReporter.seenKey) == older.modified)
        let relaunched = IssueReporter(crashStore: store, telemetry: FakeCrashTelemetryGateway(), preferences: preferences)
        #expect(try await relaunched.processNewCrashes())
        #expect(relaunched.crashes == [newer])

        _ = try await reporter.send(newer)
        #expect(reporter.crashes.isEmpty)
        #expect(preferences.date(forKey: IssueReporter.seenKey) == newer.modified)
    }

    @Test func handlingANewerCrashFirstKeepsTheOlderOneFindable() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let older = sampleCrash(name: "Verdict-1.ips", modified: Date(timeIntervalSince1970: 2_000))
        let newer = sampleCrash(name: "Verdict-2.ips", modified: Date(timeIntervalSince1970: 3_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        let reporter = IssueReporter(crashStore: FakeCrashReportStore(reports: [older, newer]), telemetry: FakeCrashTelemetryGateway(), preferences: preferences)
        #expect(try await reporter.processNewCrashes())

        reporter.markHandled(newer)

        #expect(reporter.crashes == [older])
        #expect(preferences.date(forKey: IssueReporter.seenKey) == cutoff)
    }

    @Test func closingTheReportWithNoCrashPendingKeepsTheCutoff() {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        let reporter = IssueReporter(
            crashStore: FakeCrashReportStore(reports: []),
            telemetry: FakeCrashTelemetryGateway(),
            preferences: preferences,
            now: { Date(timeIntervalSince1970: 9_000) }
        )

        reporter.markCrashesSeen()

        #expect(preferences.date(forKey: IssueReporter.seenKey) == cutoff)
    }

    @Test func aSendThatFinishesAfterTheReportClosedDoesNotMoveTheCutoffBack() async throws {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let older = sampleCrash(name: "Verdict-1.ips", modified: Date(timeIntervalSince1970: 2_000))
        let newer = sampleCrash(name: "Verdict-2.ips", modified: Date(timeIntervalSince1970: 3_000))
        let preferences = InMemoryPreferencesStore()
        preferences.set(cutoff, forKey: IssueReporter.seenKey)
        let reporter = IssueReporter(crashStore: FakeCrashReportStore(reports: [older, newer]), telemetry: FakeCrashTelemetryGateway(), preferences: preferences)
        #expect(try await reporter.processNewCrashes())

        reporter.markCrashesSeen()
        reporter.markHandled(older)

        #expect(preferences.date(forKey: IssueReporter.seenKey) == newer.modified)
    }
}
