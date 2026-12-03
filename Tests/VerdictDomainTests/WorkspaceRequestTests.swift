import Foundation
import Testing
@testable import VerdictDomain

struct WorkspaceRequestTests {
    @Test func imagesCanReplaceEvidenceButNotGatePatchOrClaim() throws {
        var draft = VerificationDraft()
        let image = DecisionImage(name: "fixture.jpg", jpeg: Data([1, 2, 3]))
        draft.images = [image]
        let request = try #require(VerificationMode.screen.request(from: draft))
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        #expect(object["images"] as? [String] == ["data:image/jpeg;base64,AQID"])
        #expect(VerificationMode.verify.request(from: draft) == nil)
        draft.claim = "The status indicator is green."
        #expect(VerificationMode.verify.request(from: draft)?.images == [image])
        #expect(VerificationMode.gate.request(from: draft) == nil)
        draft.patch = "Use green for ready"
        #expect(VerificationMode.gate.request(from: draft) != nil)
        draft.images = Array(repeating: image, count: DecisionImage.limit + 1)
        #expect(VerificationMode.screen.request(from: draft) == nil)
    }

    @Test func switchingQuestionTabsKeepsEditsButOnlySendsActiveQuestions() throws {
        var draft = VerificationDraft()
        draft.content = "The account shows two charges."
        draft.questionSet.select(.multiple)
        draft.questionSet.questions[0].prompt = "Who should handle this?"
        draft.questionSet.questions[0].choices = [.init("Billing"), .init("Support")]
        draft.questionSet.questions[1].kind = .noul
        #expect(VerificationMode.screen.request(from: draft) == nil)
        draft.questionSet.select(.single)
        #expect(VerificationMode.screen.request(from: draft)?.questions.map(\.key) == ["q1"])
        draft.questionSet.questions[0].choices[1].text = " billing "
        #expect(VerificationMode.screen.request(from: draft) == nil)
        draft.questionSet.questions[0].choices[1].text = "Support"
        draft.questionSet.select(.multiple)
        draft.questionSet.questions[1].prompt = "Is a refund needed?"
        let request = try #require(VerificationMode.screen.request(from: draft))
        #expect(request.questions.map(\.kind) == [.choice, .noul])
        draft.questionSet.select(.preset)
        let preset = try #require(VerificationMode.screen.request(from: draft))
        #expect(preset.questions.map(\.key) == ["injection", "substance"])
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(preset)) as? [String: Any])
        #expect(object["images"] == nil)
    }

    @Test func scoresUseAnOrderedRubricAndRejectOutOfRangeReplies() throws {
        var question = DraftQuestion()
        question.kind = .score
        question.prompt = "How urgent is this?"
        question.levels = [.init("Can wait"), .init("Today"), .init("Now")]
        let resolved = try #require(question.resolve(key: "urgency"))
        let wire = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(resolved)) as? [String: Any])
        #expect(wire["criteria"] as? [String] == ["Can wait", "Today", "Now"])
        func response(_ score: Double) throws -> DecisionResponse {
            let json = #"{"answers":{"urgency":{"type":"score","score":\#(score),"probabilities":{"0":0,"1":0.75,"2":0.25}}}}"#
            return try DecisionResponse.validated(Data(json.utf8), for: [resolved], requestTime: .zero)
        }
        let answer = try #require(response(1.25).answer("urgency"))
        guard case .score(let value, let rows) = answer.outcome else {
            Issue.record("Expected a numeric score"); return
        }
        #expect(value == 1.25)
        #expect(rows.map(\.title) == ["Can wait", "Today", "Now"])
        #expect(rows.map(\.probability) == [0, 0.75, 0.25])
        #expect(throws: DecisionsError.self) { try response(3) }
    }
}
