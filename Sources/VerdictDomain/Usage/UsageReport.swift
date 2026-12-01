import Foundation

public struct UsageReport: Equatable, Sendable {
    public let days: [UsageDay]

    public init(days: [UsageDay]) {
        self.days = days
    }

    public var totals: [UsageTotal] {
        Dictionary(grouping: days, by: \.agent)
            .map { agent, rows in
                UsageTotal(
                    agent: agent,
                    requests: rows.reduce(0) { $0 + $1.requests },
                    inputTokens: rows.reduce(0) { $0 + $1.inputTokens },
                    outputTokens: rows.reduce(0) { $0 + $1.outputTokens }
                )
            }
            .sorted { ($0.requests, $1.agent) > ($1.requests, $0.agent) }
    }

    public var dateRange: ClosedRange<Date>? {
        guard let first = days.first?.date, let last = days.last?.date else { return nil }
        return first...last
    }

    public static func decode(_ data: Data) throws -> UsageReport {
        let rows: [Row]
        do {
            rows = try JSONDecoder().decode([Row].self, from: data)
        } catch {
            throw UsageReportError.unreadable
        }
        var merged: [UsageDay.ID: UsageDay] = [:]
        var totals: [String: (Int, Int, Int)] = [:]
        for row in rows {
            guard row.requests >= 0, row.inputTokens >= 0, row.outputTokens >= 0 else {
                throw UsageReportError.negativeCount(row.day)
            }
            guard let date = try? Date(row.day, strategy: Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) else {
                throw UsageReportError.invalidDay(row.day)
            }
            let agent = row.apiKeyName?.trimmed.nonEmpty ?? row.apiKeyId
            let id = UsageDay.ID(date: date, agent: agent)
            let previous = merged[id]
            let total = totals[agent] ?? (0, 0, 0)
            guard let totalRequests = Self.sum(row.requests, total.0),
                  let totalInput = Self.sum(row.inputTokens, total.1),
                  let totalOutput = Self.sum(row.outputTokens, total.2)
            else { throw UsageReportError.countTooLarge(agent) }
            totals[agent] = (totalRequests, totalInput, totalOutput)
            merged[id] = UsageDay(
                date: date,
                agent: agent,
                requests: row.requests + (previous?.requests ?? 0),
                inputTokens: row.inputTokens + (previous?.inputTokens ?? 0),
                outputTokens: row.outputTokens + (previous?.outputTokens ?? 0)
            )
        }
        return UsageReport(days: merged.values.sorted { ($0.date, $0.agent) < ($1.date, $1.agent) })
    }

    private static func sum(_ lhs: Int, _ rhs: Int) -> Int? {
        let (value, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? nil : value
    }

    private struct Row: Decodable {
        let day: String
        let apiKeyId: String
        let apiKeyName: String?
        let requests: Int
        let inputTokens: Int
        let outputTokens: Int
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
