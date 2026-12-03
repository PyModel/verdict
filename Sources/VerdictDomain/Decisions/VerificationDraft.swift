public struct VerificationDraft: Equatable, Sendable {
    public var claim = ""
    public var evidence = ""
    public var patch = ""
    public var content = ""
    public var purpose = ""
    public var images: [DecisionImage] = []
    public var questionSet = DraftQuestionSet()

    public init() {}

    public static func appending(_ pasted: String, to text: String) -> String {
        guard !text.isEmpty else { return pasted }
        return text.hasSuffix("\n") ? text + pasted : text + "\n" + pasted
    }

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
