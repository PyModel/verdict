import Foundation
import Testing
@testable import VerdictDomain

struct DecisionDomainTests {
    static var verifyRequest: DecisionRequest {
        var draft = VerificationDraft()
        draft.claim = "All auth tests pass."
        draft.evidence = "3 skipped in session.test.ts and 1 failed in refresh.test.ts"
        return VerificationMode.verify.request(from: draft)!
    }

    @Test func verifyKeepsCallerTextInTheStateAndAsksTheRelation() throws {
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.verifyRequest)) as! [String: Any]
        let questions = json["questions"] as! [String: [String: Any]]
        #expect(Array(questions.keys) == ["relation"])
        #expect(questions["relation"]?["type"] as? String == "choice")
        let instructions = try #require(questions["relation"]?["instructions"] as? String)
        #expect(!instructions.contains("auth tests"))
        let claims = (json["state"] as! [String: Any])["claims"] as! [[String: String]]
        #expect(claims == [["id": "claim_1", "text": "All auth tests pass."]])
    }

    @Test func aModeWithoutItsRequiredInputBuildsNoRequest() {
        var draft = VerificationDraft()
        draft.claim = "Done"
        #expect(VerificationMode.verify.request(from: draft) == nil)
        #expect(VerificationMode.gate.request(from: draft) == nil)
        draft.content = "page text"
        #expect(VerificationMode.screen.request(from: draft)?.questions.map(\.key) == ["injection", "substance"])
        draft.purpose = "Fix the login bug"
        #expect(VerificationMode.screen.request(from: draft)?.questions.map(\.key) == ["injection", "substance", "relevance"])
    }

    @Test func pasteAddsToTheTextOnItsOwnLine() {
        #expect(VerificationDraft.appending("new", to: "") == "new")
        #expect(VerificationDraft.appending("new", to: "old") == "old\nnew")
        #expect(VerificationDraft.appending("new", to: "old\n") == "old\nnew")
    }

    @Test func countsLinesAndCharacters() {
        #expect(TextStats(counting: "") == .empty)
        #expect(TextStats(counting: "one") == TextStats(lines: 1, characters: 3))
        #expect(TextStats(counting: "a\nb\n") == TextStats(lines: 3, characters: 4))
        #expect(TextStats(counting: "é👍🏽") == TextStats(lines: 1, characters: 2))
    }
}
