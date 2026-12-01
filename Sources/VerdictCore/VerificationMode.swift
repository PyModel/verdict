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
        guard fields.filter(\.isRequired).allSatisfy({ !draft[$0].trimmed.isEmpty }) else { return nil }
        switch self {
        case .verify:
            return DecisionRequest(
                state: [
                    "purpose": .text("Verify each claim in claims against the evidence in evidence."),
                    "claims": .items([["id": "claim_1", "text": draft.claim]]),
                    "evidence": .items([["id": "evidence", "text": draft.evidence]]),
                ],
                questions: [DecisionQuestion.relation]
            )
        case .gate:
            return DecisionRequest(
                state: [
                    "purpose": .text("Review the patch and verify each claim in claims against the evidence in evidence."),
                    "patch": .text(draft.patch),
                    "claims": .items([["id": "claim_1", "text": draft.claim]]),
                    "evidence": .items([["id": "test_output", "text": draft.evidence]]),
                ],
                questions: [DecisionQuestion.relation, DecisionQuestion.safeToApply]
            )
        case .screen:
            let purpose = draft.purpose.trimmed
            var questions = [DecisionQuestion.injection, DecisionQuestion.substance]
            if !purpose.isEmpty {
                questions.append(DecisionQuestion.relevance(to: purpose))
            }
            return DecisionRequest(
                state: ["content": .text(draft.content), "purpose": purpose.isEmpty ? .null : .text(purpose)],
                questions: questions
            )
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
