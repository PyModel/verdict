import Foundation

public struct UsageSummary: Equatable, Sendable {
    public let requests: Int
    public let failures: Int
    public let inputTokens: Int
    public let medianMilliseconds: Int?
    public let lastRequest: Date?

    public init(requests: [AgentRequest]) {
        self.requests = requests.count
        self.failures = requests.count { !$0.succeeded }
        self.inputTokens = requests.reduce(0) { $0 &+ $1.inputTokens }
        let durations = requests.compactMap(\.durationMilliseconds).sorted()
        self.medianMilliseconds = durations.isEmpty ? nil : durations[durations.count / 2]
        self.lastRequest = requests.map(\.time).max()
    }

    public var successRate: Double? {
        requests == 0 ? nil : Double(requests - failures) / Double(requests)
    }
}
