public struct UsageTotal: Identifiable, Equatable, Sendable {
    public let agent: String
    public let requests: Int
    public let inputTokens: Int
    public let outputTokens: Int

    public init(agent: String, requests: Int, inputTokens: Int, outputTokens: Int) {
        self.agent = agent
        self.requests = requests
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    public var id: String { agent }
}
