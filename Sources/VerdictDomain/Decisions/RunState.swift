import Foundation

public enum RunState: Equatable, Sendable {
    case idle
    case running
    case finished(CompletedRun)
    case failed(String)

    public var isRunning: Bool {
        self == .running
    }
}

public struct CompletedRun: Equatable, Sendable {
    public let response: DecisionResponse
    public let draft: VerificationDraft
    public let completedAt: Date

    public init(response: DecisionResponse, draft: VerificationDraft, completedAt: Date) {
        self.response = response
        self.draft = draft
        self.completedAt = completedAt
    }
}
