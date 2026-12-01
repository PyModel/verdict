public enum DraftField: String, CaseIterable, Identifiable, Sendable {
    case claim
    case evidence
    case patch
    case content
    case purpose

    public var id: Self { self }

    public var title: String {
        switch self {
        case .claim: "Claim"
        case .evidence: "Evidence"
        case .patch: "Patch"
        case .content: "Content"
        case .purpose: "Purpose"
        }
    }

    public var prompt: String {
        switch self {
        case .claim: "What the agent says is true, e.g. All auth tests pass."
        case .evidence: "Raw test output, logs or the source the claim cites."
        case .patch: "The diff the agent wants to land."
        case .content: "Fetched or pasted text to screen."
        case .purpose: "Optional: what the agent is trying to do."
        }
    }

    public var isMultiline: Bool {
        switch self {
        case .evidence, .patch, .content: true
        case .claim, .purpose: false
        }
    }

    public var isRequired: Bool { self != .purpose }
}
