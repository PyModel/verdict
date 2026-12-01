import Foundation

public struct UsageDay: Identifiable, Equatable, Sendable {
    public struct ID: Hashable, Sendable {
        public let date: Date
        public let agent: String
    }

    public let date: Date
    public let agent: String
    public let requests: Int
    public let inputTokens: Int
    public let outputTokens: Int

    public var id: ID { ID(date: date, agent: agent) }
}
