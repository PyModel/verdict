public enum IssueKind: String, CaseIterable, Identifiable, Sendable {
    case bug
    case crash
    case feature

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .bug: "Bug"
        case .crash: "Crash"
        case .feature: "Feature Request"
        }
    }

    public var titlePrefix: String {
        switch self {
        case .bug: "Bug: "
        case .crash: "Crash: "
        case .feature: "Feature: "
        }
    }

    public var detailsPrompt: String {
        switch self {
        case .bug: "What happened, what you expected, and the steps to make it happen again."
        case .crash: "What you were doing when Verdict quit."
        case .feature: "What you would like Verdict to do, and why."
        }
    }
}
