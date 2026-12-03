import Foundation
import os
import Testing
import VerdictDomain
@testable import VerdictApplication

private final class FakeRequestLogReader: RequestLogReader, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<(lines: [Substring], size: UInt64, error: (any Error)?)>(initialState: ([], 0, nil))

    func append(_ line: String) {
        lock.withLock {
            $0.lines.append(Substring(line))
            $0.size += 1
        }
    }

    func clearRequests() throws {
        try lock.withLock { state in
            if let error = state.error { throw error }
            state.lines = []
            state.size = 0
        }
    }

    func fail(with error: any Error) {
        lock.withLock { $0.error = error }
    }

    func readRequestsIfChanged(since previous: LogStamp?) throws -> RequestLogReadResult? {
        try lock.withLock { state in
            if let error = state.error { throw error }
            let stamp = LogStamp(fileNumber: 1, size: state.size, modified: nil)
            guard stamp != previous else { return nil }
            return RequestLogReadResult(stamp: stamp, requests: AgentRequest.parse(lines: state.lines))
        }
    }
}

@MainActor
struct UsageModelTests {
    private let preferences = InMemoryPreferencesStore()

    private func row(_ time: Int, _ client: String) -> String {
        #"{"time_ms":\#(time),"client":"\#(client)","status":200,"duration_ms":10,"input_tokens":5,"questions":1}"#
    }

    @Test func startsEmptyThenShowsNewRequestsNewestFirst() async {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences) { Date(timeIntervalSince1970: 10) }
        #expect(!model.hasLoaded)
        await model.refresh()
        #expect(model.hasLoaded)
        #expect(!model.hasRequests)

        reader.append(row(1_000, "codex"))
        reader.append(row(2_000, "claude-code"))
        await model.refresh()
        #expect(model.hasRequests)
        #expect(model.recent.map(\.agent) == ["Claude Code", "Codex"])
        #expect(model.agentOrder == ["Codex", "Claude Code"])
        #expect(model.snapshot.summary.requests == 2)

        model.range = .day
        #expect(model.snapshot.range == .day)
        #expect(model.snapshot.summary.requests == 2)
    }

    @Test func selectingAnAgentFocusesTheNumbersButKeepsEveryAgentListed() async {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences) { Date(timeIntervalSince1970: 10) }
        reader.append(row(1_000, "codex"))
        reader.append(row(2_000, "claude-code"))
        reader.append(row(3_000, "claude-code"))
        await model.refresh()
        #expect(model.focus == model.snapshot)

        model.selectedAgent = "Claude Code"
        #expect(model.focus.summary.requests == 2)
        #expect(model.focus.domain == model.snapshot.domain)
        #expect(model.snapshot.agents.count == 2)
        #expect(model.focusedRecent.map(\.agent) == ["Claude Code", "Claude Code"])

        model.selectedAgent = "Gone"
        #expect(model.selectedAgent == nil)
        #expect(model.focus.summary.requests == 3)
    }

    @Test func exportIncludesHistoryOutsideEveryFilterAndClearResetsTheOverview() async throws {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences) { Date(timeIntervalSince1970: 1_000_000) }
        reader.append(row(1, "codex"))
        for i in 1...UsageModel.recentLimit { reader.append(row(i + 1, "pi")) }
        await model.refresh()
        model.range = .day
        model.selectedAgent = "Pi"
        #expect(model.focus.summary.requests == 0)
        #expect(model.focusedRecent.count == UsageModel.recentLimit)
        #expect(model.requestsForExport.first?.agent == "Codex")
        #expect(model.requestsForExport.count == UsageModel.recentLimit + 1)

        try await model.clearUsage()
        #expect(!model.hasRequests)
        #expect(model.selectedAgent == nil)
        #expect(model.recent.isEmpty)
        #expect(model.requestsForExport.isEmpty)
        reader.append(row(1_000_000_000, "pi"))
        await model.refresh()
        #expect(model.requestsForExport.map(\.agent) == ["Pi"])
    }

    @Test func onboardingRequiresSuccessfulAgentTrafficAcrossAllRetainedHistory() async {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences)
        reader.append(row(1, "fixture-qa"))
        reader.append(row(2, "verdict-mcp-e2e"))
        reader.append(#"{"time_ms":3,"client":"pi","status":401}"#)
        await model.refresh()
        #expect(model.hasRequests)
        #expect(!model.didRecordAgentUsage)

        reader.append(row(4, "codex"))
        for i in 1...UsageModel.recentLimit { reader.append(row(i + 4, "curl")) }
        await model.refresh()
        model.selectedAgent = "curl"
        #expect(!model.recent.contains { $0.client == "codex" })
        #expect(model.focus.summary.requests == 0)
        #expect(model.didRecordAgentUsage)
    }

    @Test func oneSuccessfulAgentRequestIsRememberedAfterClearAndRelaunch() async throws {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences)
        #expect(!model.didRecordAgentUsage)
        reader.append(row(1_000, "codex"))
        await model.refresh()
        #expect(model.didRecordAgentUsage)

        try await model.clearUsage()
        #expect(!model.hasRequests)
        #expect(model.didRecordAgentUsage)

        let reopened = UsageModel(reader: reader, preferences: preferences)
        await reopened.refresh()
        #expect(!reopened.hasRequests)
        #expect(reopened.didRecordAgentUsage)
    }

    @Test func aReadFailureKeepsTheLastNumbers() async {
        let reader = FakeRequestLogReader()
        let model = UsageModel(reader: reader, preferences: preferences) { Date(timeIntervalSince1970: 10) }
        reader.append(row(1_000, "codex"))
        await model.refresh()
        reader.fail(with: CocoaError(.fileReadNoPermission))
        reader.append(row(2_000, "codex"))
        await model.refresh()
        #expect(model.readError != nil)
        #expect(model.snapshot.summary.requests == 1)
    }
}
