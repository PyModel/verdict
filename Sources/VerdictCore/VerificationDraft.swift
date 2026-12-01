public struct VerificationDraft: Equatable, Sendable {
    public var claim = ""
    public var evidence = ""
    public var patch = ""
    public var content = ""
    public var purpose = ""

    public init() {}

    public subscript(field: DraftField) -> String {
        get {
            switch field {
            case .claim: claim
            case .evidence: evidence
            case .patch: patch
            case .content: content
            case .purpose: purpose
            }
        }
        set {
            switch field {
            case .claim: claim = newValue
            case .evidence: evidence = newValue
            case .patch: patch = newValue
            case .content: content = newValue
            case .purpose: purpose = newValue
            }
        }
    }
}
