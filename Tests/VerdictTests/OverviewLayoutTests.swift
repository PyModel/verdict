import Foundation
import Testing
@testable import VerdictDomain
@testable import Verdict

struct OverviewLayoutTests {
    static let day1 = Date(timeIntervalSince1970: 86_400)
    static let day2 = Date(timeIntervalSince1970: 172_800)

    static func bucket(_ start: Date, _ agent: String, requests: Int, failures: Int = 0) -> UsageBucket {
        UsageBucket(start: start, agent: agent, requests: requests, failures: failures, tokens: requests * 10)
    }

    static let buckets = [
        bucket(day1, "Codex", requests: 30),
        bucket(day1, "Claude Code", requests: 70),
        bucket(day2, "Claude Code", requests: 10, failures: 0),
    ]

    @Test func stacksAgentsInLegendOrderWithAGapBelowEachUpperSegment() {
        let segments = ActivitySegment.stack(Self.buckets, order: ["Claude Code", "Codex"], metric: .requests)
        let first = segments.filter { $0.start == Self.day1 }
        #expect(first.map(\.agent) == ["Claude Code", "Codex"])
        #expect(first[0].low == 0)
        #expect(first[0].high < 70)
        #expect(first[0].high > 68)
        #expect(first[1].low == 70)
        #expect(first[1].high == 100)
        #expect(segments.filter { $0.start == Self.day2 }.map(\.high) == [10])
    }

    @Test func skipsEmptyBucketsAndFindsThePeak() {
        #expect(ActivitySegment.stack(Self.buckets, order: [], metric: .failures).isEmpty)
        #expect(ActivitySegment.peak(Self.buckets, metric: .failures) == nil)
        let peak = ActivitySegment.peak(Self.buckets, metric: .requests)
        #expect(peak?.start == Self.day1)
        #expect(peak?.total == 100)
    }

    @Test func sortsAgentsByTheChosenColumn() {
        let agents = [
            AgentUsage(agent: "A", icon: nil, requests: 10, failures: 2, tokens: 500, medianMilliseconds: 900),
            AgentUsage(agent: "B", icon: nil, requests: 40, failures: 0, tokens: 100, medianMilliseconds: 300),
            AgentUsage(agent: "C", icon: nil, requests: 20, failures: 1, tokens: 300, medianMilliseconds: nil),
        ]
        #expect(AgentSortKey.requests.sorted(agents, ascending: false).map(\.agent) == ["B", "C", "A"])
        #expect(AgentSortKey.success.sorted(agents, ascending: false).map(\.agent) == ["B", "C", "A"])
        #expect(AgentSortKey.median.sorted(agents, ascending: true).map(\.agent) == ["B", "A", "C"])
        #expect(AgentSortKey.tokens.sorted(agents, ascending: false).map(\.agent) == ["A", "C", "B"])
    }

    @Test func successBadgeIsGreenOnlyWhenNearlyEveryRequestSucceeds() {
        #expect(SuccessBadge.tint(for: 0.97) == .green)
        #expect(SuccessBadge.tint(for: 0.92) == .secondary)
        #expect(SuccessBadge.tint(for: 0.5) == .orange)
    }
}

extension OverviewLayoutTests {
    static let plot = CGRect(x: 40, y: 0, width: 600, height: 180)
    static let size = CGSize(width: 180, height: 120)

    @Test func tooltipSitsRightOfAColumnWithRoomAndTopAligned() {
        let column = CGRect(x: 100, y: 60, width: 30, height: 120)
        #expect(TooltipPlacement.origin(column: column, size: Self.size, bounds: Self.plot) == CGPoint(x: 144, y: 60))
    }

    @Test func tooltipFlipsLeftNearTheRightEdge() {
        let column = CGRect(x: 580, y: 20, width: 30, height: 160)
        let origin = TooltipPlacement.origin(column: column, size: Self.size, bounds: Self.plot)
        #expect(origin.x == CGFloat(386))
        #expect(origin.x + Self.size.width < column.minX)
    }

    @Test func aShortColumnKeepsTheTooltipInsideThePlot() {
        let column = CGRect(x: 100, y: 170, width: 30, height: 10)
        #expect(TooltipPlacement.origin(column: column, size: Self.size, bounds: Self.plot).y == 60)
    }

    @Test func withoutRoomOnEitherSideItTakesTheRoomierSideInsideTheBounds() {
        let narrow = CGRect(x: 0, y: 0, width: 300, height: 180)
        let origin = TooltipPlacement.origin(column: CGRect(x: 100, y: 40, width: 30, height: 140), size: Self.size, bounds: narrow)
        #expect(origin.x >= narrow.minX)
        #expect(origin.x + Self.size.width <= narrow.maxX)
    }
}
