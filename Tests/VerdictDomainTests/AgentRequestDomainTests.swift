import Foundation
import Testing
@testable import VerdictDomain

@Suite struct AgentRequestDomainTests {
    private func line(_ time: Int64, _ client: String, status: Int = 200, ms: Int = 120, tokens: Int = 50, remote: String = "local", error: String? = nil) -> Substring {
        let errorField = error.map { #","error":"\#($0)""# } ?? ""
        return Substring(#"{"time_ms":\#(time),"client":"\#(client)","status":\#(status),"duration_ms":\#(ms),"remote":"\#(remote)","input_tokens":\#(tokens),"output_tokens":0,"questions":2\#(errorField)}"#)
    }

    @Test func parsesEveryFieldAndSkipsBrokenLines() {
        let requests = AgentRequest.parse(lines: [
            line(1_796_000_000_000, "claude-code"),
            "not json",
            "",
            #"{"time_ms":0,"status":200}"#,
            line(1_796_000_001_000, "curl", status: 400, ms: -1, tokens: 0, remote: "network", error: "invalid_request_error"),
        ])
        #expect(requests.count == 2)
        #expect(requests[0].time == Date(timeIntervalSince1970: 1_796_000_000))
        #expect(requests[0].agent == "Claude Code")
        #expect(requests[0].inputTokens == 50)
        #expect(requests[0].questions == 2)
        #expect(requests[0].succeeded)
        #expect(requests[1].durationMilliseconds == nil)
        #expect(requests[1].fromNetwork)
        #expect(!requests[1].succeeded)
        #expect(requests[1].errorType == "invalid_request_error")
        #expect(requests[0].id != requests[1].id)
    }

    @Test(arguments: [
        ("claude-code", "Claude Code"),
        ("claude-ai", "Claude Desktop"),
        ("codex_cli_rs", "Codex"),
        ("codex-mcp-client", "Codex"),
        ("gemini-cli", "Gemini CLI"),
        ("Visual-Studio-Code", "GitHub Copilot"),
        ("pi", "Pi"),
        ("agy", "Antigravity"),
        ("antigravity-cli", "Antigravity"),
    ])
    func knownClientsMapToTheirAgent(client: String, name: String) {
        #expect(CodingAgent.matching(client: client)?.name == name)
    }

    @Test(arguments: ["api-client", "node", "", "curl", "examples"])
    func otherClientsMatchNoAgent(client: String) {
        #expect(CodingAgent.matching(client: client) == nil)
    }

    @Test func unknownClientsGetAReadableName() {
        let requests = AgentRequest.parse(lines: [line(1, "node"), line(2, ""), line(3, "my-tool")])
        #expect(requests.map(\.agent) == ["Node.js client", "Unnamed client", "my-tool"])
    }

    @Test func theSnapshotBucketsTheChosenRangeByAgent() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let hour: Int64 = 3_600_000
        let now: Int64 = 1_796_083_200_000 + 12 * hour
        let requests = AgentRequest.parse(lines: [
            line(now - 40 * hour, "codex"),
            line(now - 2 * hour, "codex"),
            line(now - 2 * hour + 1000, "codex", status: 500, tokens: 0),
            line(now - 1 * hour, "claude-code"),
        ])
        let nowDate = Date(timeIntervalSince1970: Double(now) / 1000)

        let day = UsageSnapshot(requests: requests, range: .day, now: nowDate, calendar: calendar)
        #expect(day.summary.requests == 3)
        #expect(day.buckets.count == 2)
        #expect(day.buckets[0].requests == 2)
        #expect(day.buckets[0].failures == 1)
        #expect(day.buckets[0].tokens == 50)
        #expect(day.agents.map(\.agent) == ["Codex", "Claude Code"])
        #expect(day.agents[1].icon == "claude-code")
        #expect(day.domain.upperBound == Date(timeIntervalSince1970: Double(now + hour) / 1000))

        let week = UsageSnapshot(requests: requests, range: .week, now: nowDate, calendar: calendar)
        #expect(week.summary.requests == 4)
        #expect(week.buckets.map(\.requests) == [1, 1, 2])
        #expect(UsageSnapshot(requests: [], range: .all, now: nowDate, calendar: calendar).isEmpty)
    }

    @Test func agentColorsFollowFirstAppearanceNotRank() {
        let requests = AgentRequest.parse(lines: [line(1, "codex"), line(2, "claude-code"), line(3, "claude-code"), line(4, "codex")])
        #expect(AgentOrder.byFirstAppearance(requests) == ["Codex", "Claude Code"])
    }

    @Test func theSummaryReportsMedianTimeAndSuccessRate() {
        let summary = UsageSummary(requests: AgentRequest.parse(lines: [
            line(1, "codex", ms: 100),
            line(2, "codex", ms: 300),
            line(3, "codex", status: 400, ms: 200),
            line(4, "codex", ms: -1),
        ]))
        #expect(summary.requests == 4)
        #expect(summary.failures == 1)
        #expect(summary.successRate == 0.75)
        #expect(summary.medianMilliseconds == 200)
        #expect(summary.lastRequest == Date(timeIntervalSince1970: 0.004))
        #expect(UsageSummary(requests: []).successRate == nil)
    }
}
