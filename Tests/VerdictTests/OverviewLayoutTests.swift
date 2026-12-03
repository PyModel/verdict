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

    @MainActor
    @Test func readyModelStaysOnSetupUntilTheUserChoosesToConnect() {
        typealias Step = OverviewSetupView.Step
        let ready = ServerState.ready(images: true)
        for requested: Step? in [nil, .choose, .install] {
            #expect(Step.visible(requested: requested, state: ready, busy: false, needsModel: false) == .install)
        }
    }

    @MainActor
    @Test func clearingHistoryDoesNotSendAConfiguredUserBackToAgentSetup() {
        typealias Presentation = UsagePage.Presentation
        for hasRequests in [true, false] {
            #expect(Presentation(needsSetup: false, skippedSetup: false, hasRequests: hasRequests) == .history)
        }
        #expect(Presentation(needsSetup: true, skippedSetup: false, hasRequests: false) == .setup)
        #expect(Presentation(needsSetup: true, skippedSetup: true, hasRequests: false) == .setupReminder)
    }

    @MainActor
    @Test func subtitleNamesTheCallerWithoutRelabelingTestTraffic() throws {
        #expect(UsagePage.subtitle(for: nil) == "Requests from your coding agents")
        for (client, name) in [("pi", "Pi"), ("codex-mcp-client", "Codex"), ("verdict-mcp-e2e", "verdict-mcp-e2e")] {
            let line = #"{"time_ms":1000,"client":"\#(client)","status":200}"#
            let request = try #require(AgentRequest.parse(lines: [line[...]]).first)
            let age = request.time.formatted(.relative(presentation: .named))
            #expect(UsagePage.subtitle(for: request) == "Last request from \(name) · \(age)")
        }
    }

    @Test func usageExportWritesRequestMetadataAndAnISODateButNotUnrecognizedFields() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Usage.json")
        let line = #"{"time_ms":1000,"client":"pi","status":200,"input_tokens":12,"prompt":"not for export"}"#
        let export = UsageExport(requests: AgentRequest.parse(lines: [line[...]]))
        try await export.write(to: url)
        let data = try Data(contentsOf: url)
        let rows = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(rows.count == 1)
        #expect(rows.first?["time"] as? String == "1970-01-01T00:00:01Z")
        #expect(rows.first?["client"] as? String == "pi")
        #expect(rows.first?["inputTokens"] as? Int == 12)
        #expect(rows.first?["prompt"] == nil)
        await #expect(throws: (any Error).self) { try await export.write(to: folder) }
    }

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
    static let inner = plot.insetBy(dx: TooltipPlacement.inset, dy: TooltipPlacement.inset)

    static func inside(_ origin: CGPoint, _ size: CGSize, _ bounds: CGRect = inner) -> Bool {
        origin.x >= bounds.minX && origin.y >= bounds.minY && origin.x + size.width <= bounds.maxX && origin.y + size.height <= bounds.maxY
    }

    @Test func aLeftOrCenterColumnGetsTheTooltipOnItsRightAlignedToItsTop() {
        for x: CGFloat in [60, 300] {
            let column = CGRect(x: x, y: 60, width: 30, height: 120)
            let size = CGSize(width: 180, height: 90)
            let origin = TooltipPlacement.origin(column: column, size: size, plot: Self.plot)
            #expect(origin == CGPoint(x: column.maxX + TooltipPlacement.gap, y: 60))
            #expect(Self.inside(origin, size))
        }
    }

    @Test func theRightmostColumnFlipsTheTooltipLeftWithoutCoveringIt() {
        let column = CGRect(x: 590, y: 20, width: 30, height: 160)
        let origin = TooltipPlacement.origin(column: column, size: Self.size, plot: Self.plot)
        #expect(origin.x == column.minX - TooltipPlacement.gap - Self.size.width)
        #expect(origin.x + Self.size.width <= column.minX)
        #expect(Self.inside(origin, Self.size))
    }

    @Test func aShortColumnClampsTheTooltipInsideThePlot() {
        let column = CGRect(x: 100, y: 170, width: 30, height: 10)
        let origin = TooltipPlacement.origin(column: column, size: Self.size, plot: Self.plot)
        #expect(origin.y == Self.inner.maxY - Self.size.height)
        #expect(Self.inside(origin, Self.size))
    }

    @Test func aTallColumnNeverPushesTheTooltipAboveThePlot() {
        let column = CGRect(x: 100, y: 0, width: 30, height: 180)
        #expect(TooltipPlacement.origin(column: column, size: Self.size, plot: Self.plot).y == Self.inner.minY)
    }

    @Test func roomIsTheWiderSideSoTheTooltipShrinksToFitThere() {
        let narrow = CGRect(x: 0, y: 0, width: 360, height: 180)
        let column = CGRect(x: 140, y: 40, width: 30, height: 140)
        let room = TooltipPlacement.room(column: column, plot: narrow)
        #expect(room.width == CGFloat(168))
        #expect(room.height == CGFloat(164))
        let shrunk = CGSize(width: room.width, height: 100)
        let origin = TooltipPlacement.origin(column: column, size: shrunk, plot: narrow)
        #expect(origin.x == column.maxX + TooltipPlacement.gap)
        #expect(origin.x >= column.maxX)
        #expect(Self.inside(origin, shrunk, narrow.insetBy(dx: 8, dy: 8)))
    }

    @Test func aVeryNarrowChartKeepsTheTooltipInsideIt() {
        let tiny = CGRect(x: 0, y: 0, width: 200, height: 180)
        let column = CGRect(x: 85, y: 40, width: 30, height: 140)
        let room = TooltipPlacement.room(column: column, plot: tiny)
        #expect(room.width == CGFloat(184))
        let origin = TooltipPlacement.origin(column: column, size: CGSize(width: 184, height: 90), plot: tiny)
        #expect(Self.inside(origin, CGSize(width: 184, height: 90), tiny.insetBy(dx: 8, dy: 8)))
    }

    @Test func acrossWidthsAndColumnsTheCardStaysInsideAndOffTheColumnWhenItFits() {
        for width: CGFloat in [300, 420, 560, 760, 1200] {
            let plot = CGRect(x: 36, y: 0, width: width, height: 170)
            let inner = plot.insetBy(dx: TooltipPlacement.inset, dy: TooltipPlacement.inset)
            for step in stride(from: plot.minX + 4, to: plot.maxX - 30, by: 17) {
                for top: CGFloat in [0, 40, 120, 165] {
                    let column = CGRect(x: step, y: top, width: 26, height: plot.maxY - top)
                    let room = TooltipPlacement.room(column: column, plot: plot)
                    let size = CGSize(width: min(190, room.width), height: min(150, room.height))
                    let origin = TooltipPlacement.origin(column: column, size: size, plot: plot)
                    let card = CGRect(origin: origin, size: size)
                    #expect(inner.insetBy(dx: -0.5, dy: -0.5).contains(card), "width \(width) column \(column) card \(card)")
                    if room.width < inner.width {
                        #expect(!card.intersects(column), "width \(width) column \(column) card \(card)")
                    }
                }
            }
        }
    }
}

