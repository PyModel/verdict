import Foundation

public struct UsageDay: Identifiable, Equatable, Sendable {
    public struct ID: Hashable, Sendable {
        public let date: Date
        public let agent: String

        public init(date: Date, agent: String) {
            self.date = date
            self.agent = agent
        }
    }

    public let date: Date
    public let agent: String
    public let requests: Int
    public let inputTokens: Int
    public let outputTokens: Int

    public init(date: Date, agent: String, requests: Int, inputTokens: Int, outputTokens: Int) {
        self.date = date
        self.agent = agent
        self.requests = requests
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    public var id: ID { ID(date: date, agent: agent) }
}
