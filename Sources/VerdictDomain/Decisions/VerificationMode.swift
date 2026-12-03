public enum VerificationMode: String, CaseIterable, Identifiable, Sendable {
    case gate
    case screen
    case verify

    public var id: Self { self }

    public var title: String {
        switch self {
        case .gate: "Gate"
        case .screen: "Screen"
        case .verify: "Verify"
        }
    }

    public var toolName: String { "verdict_\(rawValue)" }

    public var summary: String {
        switch self {
        case .gate: "Check a completion claim against the patch and its real test output."
        case .screen: "Judge fetched or pasted text before an agent reads it."
        case .verify: "Check a claim against the evidence it cites."
        }
    }

    public var fields: [DraftField] {
        switch self {
        case .gate: [.claim, .patch, .evidence]
        case .screen: [.content, .purpose]
        case .verify: [.claim, .evidence]
        }
    }

    public var primaryQuestion: String? {
        switch self {
        case .gate, .verify: "relation"
        case .screen: nil
        }
    }

    public func request(from draft: VerificationDraft) -> DecisionRequest? {
        guard draft.images.count <= DecisionImage.limit else { return nil }
        for field in fields where field.isRequired && draft[field].trimmed.isEmpty {
            guard !draft.images.isEmpty && (field == .content || field == .evidence) else { return nil }
        }
        guard let questions = draft.questionSet.resolve(defaults: defaultQuestions(for: draft)) else { return nil }
        return DecisionRequest(state: state(for: draft), questions: questions, images: draft.images)
    }

    public func defaultQuestions(for draft: VerificationDraft) -> [DecisionQuestion] {
        switch self {
        case .verify: return [.relation]
        case .gate: return [.relation, .safeToApply]
        case .screen:
            let purpose = draft.purpose.trimmed
            return [.injection, .substance] + (purpose.isEmpty ? [] : [.relevance(to: purpose)])
        }
    }

    private func state(for draft: VerificationDraft) -> [String: DecisionRequest.StateValue] {
        switch self {
        case .verify:
            return [
                "purpose": .text("Verify each claim in claims against the evidence in evidence."),
                "claims": .items([["id": "claim_1", "text": draft.claim]]),
                "evidence": .items([["id": "evidence", "text": draft.evidence]]),
            ]
        case .gate:
            return [
                "purpose": .text("Review the patch and verify each claim in claims against the evidence in evidence."),
                "patch": .text(draft.patch),
                "claims": .items([["id": "claim_1", "text": draft.claim]]),
                "evidence": .items([["id": "test_output", "text": draft.evidence]]),
            ]
        case .screen:
            let purpose = draft.purpose.trimmed
            return ["content": .text(draft.content), "purpose": purpose.isEmpty ? .null : .text(purpose)]
        }
    }
}
