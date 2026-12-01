public struct RuntimeSizes: Hashable, Sendable {
    public var contextSize: Int
    public var parallelSlots: Int
    public var batchSize: Int

    public init(contextSize: Int, parallelSlots: Int, batchSize: Int) {
        self.contextSize = contextSize
        self.parallelSlots = parallelSlots
        self.batchSize = batchSize
    }

    public var tokensPerRequest: Int {
        min(contextSize / parallelSlots, batchSize)
    }
}

public enum RuntimeTuning: String, Codable, Sendable {
    case automatic
    case manual
}
