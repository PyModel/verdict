public struct UsageTotal: Identifiable, Equatable, Sendable {
    public let agent: String
    public let requests: Int
    public let inputTokens: Int
    public let outputTokens: Int

    public var id: String { agent }
}
