public enum DashboardDestination: Hashable, Sendable {
    case decision(VerificationMode)
    case server
    case model
    case connection
    case serverLog
    case usage
    case agents

    public var mode: VerificationMode? {
        if case .decision(let mode) = self { mode } else { nil }
    }
}
