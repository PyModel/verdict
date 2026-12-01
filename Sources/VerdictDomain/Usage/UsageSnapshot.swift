import Foundation

public struct UsageBucket: Identifiable, Equatable, Sendable {
    public struct ID: Hashable, Sendable {
        public let start: Date
        public let agent: String
    }

    public let start: Date
    public let agent: String
    public let requests: Int
    public let failures: Int
    public let tokens: Int

    public var id: ID { ID(start: start, agent: agent) }
}

public struct AgentUsage: Identifiable, Equatable, Sendable {
    public let agent: String
    public let icon: String?
    public let requests: Int
    public let failures: Int
    public let tokens: Int
    public let medianMilliseconds: Int?

    public var id: String { agent }

    public var successRate: Double {
        requests == 0 ? 0 : Double(requests - failures) / Double(requests)
    }
}

public struct UsageSnapshot: Equatable, Sendable {
    public let range: UsageRange
    public let domain: ClosedRange<Date>
    public let summary: UsageSummary
    public let buckets: [UsageBucket]
    public let agents: [AgentUsage]

    public init(requests all: [AgentRequest], range: UsageRange, agent: String? = nil, now: Date = .now, calendar: Calendar = .current) {
        let domain = range.domain(now: now, earliest: all.first?.time, calendar: calendar)
        let requests = all.filter { domain.contains($0.time) && (agent == nil || $0.agent == agent) }
        self.range = range
        self.domain = domain
        self.summary = UsageSummary(requests: requests)

        var buckets: [UsageBucket.ID: UsageBucket] = [:]
        for request in requests {
            let start = calendar.dateInterval(of: range.bucket, for: request.time)?.start ?? request.time
            let id = UsageBucket.ID(start: start, agent: request.agent)
            let previous = buckets[id]
            buckets[id] = UsageBucket(
                start: start,
                agent: request.agent,
                requests: (previous?.requests ?? 0) + 1,
                failures: (previous?.failures ?? 0) + (request.succeeded ? 0 : 1),
                tokens: (previous?.tokens ?? 0) &+ request.inputTokens
            )
        }
        self.buckets = buckets.values.sorted { ($0.start, $0.agent) < ($1.start, $1.agent) }

        self.agents = Dictionary(grouping: requests, by: \.agent)
            .map { agent, rows in
                let summary = UsageSummary(requests: rows)
                return AgentUsage(
                    agent: agent,
                    icon: rows.first?.agentIcon,
                    requests: summary.requests,
                    failures: summary.failures,
                    tokens: summary.inputTokens,
                    medianMilliseconds: summary.medianMilliseconds
                )
            }
            .sorted { ($0.requests, $1.agent) > ($1.requests, $0.agent) }
    }

    public var isEmpty: Bool { summary.requests == 0 }
}

public enum AgentOrder {
    public static func byFirstAppearance(_ requests: [AgentRequest]) -> [String] {
        var seen: Set<String> = []
        return requests.compactMap { seen.insert($0.agent).inserted ? $0.agent : nil }
    }
}
