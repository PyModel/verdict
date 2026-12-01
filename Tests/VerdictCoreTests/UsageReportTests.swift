import Foundation
import Testing
@testable import VerdictCore

@Suite struct UsageReportTests {
    private func row(_ day: String, _ name: String?, id: String = "key_a", requests: Int, input: Int = 10, output: Int = 1) -> String {
        let nameField = name.map { "\"\($0)\"" } ?? "null"
        return """
        {"day":"\(day)","workspaceId":"ws","apiKeyId":"\(id)","apiKeyName":\(nameField),"apiKeyCreatorEmail":"someone@example.com","userId":null,"userEmail":null,"requests":\(requests),"inputTokens":\(input),"outputTokens":\(output)}
        """
    }

    private func report(_ rows: [String]) throws -> UsageReport {
        try UsageReport.decode(Data("[\(rows.joined(separator: ","))]".utf8))
    }

    @Test func rowsForTheSameAgentAndDayAreAddedTogether() throws {
        let usage = try report([
            row("2026-10-31", "m5_max", requests: 2203, input: 100, output: 7),
            row("2026-10-31", "m5_max", requests: 108, input: 20, output: 3),
            row("2026-11-01", "m5_max", requests: 500),
        ])
        #expect(usage.days.count == 2)
        #expect(usage.days[0].requests == 2311)
        #expect(usage.days[0].inputTokens == 120)
        #expect(usage.days[0].outputTokens == 10)
    }

    @Test func totalsAreGroupedByAgentAndSortedByRequests() throws {
        let usage = try report([
            row("2026-11-22", "claude-m5", id: "key_b", requests: 5),
            row("2026-11-22", "m5_max", requests: 40),
            row("2026-11-23", "claude-m5", id: "key_b", requests: 7),
        ])
        #expect(usage.totals.map(\.agent) == ["m5_max", "claude-m5"])
        #expect(usage.totals.map(\.requests) == [40, 12])
    }

    @Test func aMissingKeyNameFallsBackToTheKeyID() throws {
        let usage = try report([row("2026-11-22", nil, id: "key_z", requests: 1), row("2026-11-23", "  ", id: "key_y", requests: 1)])
        #expect(Set(usage.totals.map(\.agent)) == ["key_z", "key_y"])
    }

    @Test func malformedExportsAreRejected() throws {
        #expect(throws: UsageReportError.unreadable) { try UsageReport.decode(Data("{}".utf8)) }
        #expect(throws: UsageReportError.unreadable) { try UsageReport.decode(Data("[{\"day\":\"2026-11-22\"}]".utf8)) }
        #expect(throws: UsageReportError.invalidDay("yesterday")) { try report([row("yesterday", "a", requests: 1)]) }
        #expect(throws: UsageReportError.negativeCount("2026-11-22")) { try report([row("2026-11-22", "a", requests: -1)]) }
    }

    @Test func theDateRangeSpansTheFirstAndLastDay() throws {
        let usage = try report([row("2026-11-30", "a", requests: 1), row("2026-10-31", "a", requests: 1)])
        let range = try #require(usage.dateRange)
        #expect(range.lowerBound < range.upperBound)
        #expect(usage.days.first?.date == range.lowerBound)
    }
}

@Suite struct UsageReportCalendarTests {
    @Test func aDayIsReadAsThatCalendarDayInTheLocalTimeZone() throws {
        let json = #"[{"day":"2026-10-31","apiKeyId":"k","apiKeyName":"a","requests":1,"inputTokens":1,"outputTokens":1}]"#
        let date = try #require(try UsageReport.decode(Data(json.utf8)).days.first?.date)
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        #expect(parts.year == 2026 && parts.month == 10 && parts.day == 31)
    }
}

struct UsageImportTests {
    @Test func anImportKeepsItsOwnCopyAndABadFileLeavesTheCopyAlone() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appending(path: "export.json")
        let stored = folder.appending(path: "Verdict/usage.json")
        try Data(#"[{"day":"2026-10-30","apiKeyId":"key_a","apiKeyName":"Codex","requests":3,"inputTokens":10,"outputTokens":1}]"#.utf8).write(to: source)

        let imported = try UsageReport.importFile(source, to: stored)
        try FileManager.default.removeItem(at: source)

        #expect(try UsageReport.load(stored) == imported)
        let bad = folder.appending(path: "bad.json")
        try Data("not json".utf8).write(to: bad)
        #expect(throws: UsageReportError.self) { try UsageReport.importFile(bad, to: stored) }
        #expect(try UsageReport.load(stored) == imported)
    }
}
