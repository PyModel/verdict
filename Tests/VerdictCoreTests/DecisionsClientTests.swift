import Foundation
import Testing
@testable import VerdictCore

struct DecisionsClientTests {
    static let contradicted = #"""
    {"model":"pplx-decider-flash-v1.3","answers":{"relation":{"type":"choice","choice":"contradicts",
    "probabilities":{"supports":0.02,"contradicts":0.94,"says_nothing":0.04},"confidence":0.9}},
    "usage":{"input_tokens":316,"output_tokens":0}}
    """#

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

    @Test func aValidReplyKeepsTheServerChoiceAndEveryProbability() async throws {
        let (session, url) = StubProtocol.session(replying: 200, body: Self.contradicted)
        let response = try await DecisionsClient(session: session).send(Self.verifyRequest, to: url, secretFile: nil)
        let relation = try #require(response.answer("relation"))
        #expect(relation.choice?.key == "contradicts")
        #expect(relation.rows.map(\.key) == ["contradicts", "says_nothing", "supports"])
        #expect(relation.rows.map(\.probability) == [0.94, 0.04, 0.02])
        #expect(response.inputTokens == 316)
        #expect(response.model == "pplx-decider-flash-v1.3")
        #expect(response.rawJSON.contains("\"choice\" : \"contradicts\""))
        #expect(StubProtocol.lastRequest(to: url)?.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: [
        #"{"answers":{}}"#,
        #"{"answers":{"relation":{"type":"noul","noul":0.5}}}"#,
        #"{"answers":{"relation":{"type":"choice","choice":"maybe","probabilities":{"supports":0.2,"contradicts":0.7,"says_nothing":0.1}}}}"#,
        #"{"answers":{"relation":{"type":"choice","choice":"supports","probabilities":{"supports":1.4,"contradicts":-0.5,"says_nothing":0.1}}}}"#,
        #"{"answers":{"relation":{"type":"choice","choice":"supports","probabilities":{"supports":0.5,"contradicts":0.2,"says_nothing":0.1}}}}"#,
        #"{"answers":{"relation":{"type":"choice","choice":"supports","probabilities":{"supports":0.9,"contradicts":0.1}}}}"#,
        "not json",
    ])
    func aMalformedReplyIsRejectedNotRepaired(body: String) async throws {
        let (session, url) = StubProtocol.session(replying: 200, body: body)
        await #expect {
            try await DecisionsClient(session: session).send(Self.verifyRequest, to: url, secretFile: nil)
        } throws: { error in
            guard case .invalidResponse = error as? DecisionsError else { return false }
            return true
        }
    }

    @Test func aNoulOutsideZeroToOneIsRejected() async throws {
        var draft = VerificationDraft()
        draft.content = "text"
        let request = try #require(VerificationMode.screen.request(from: draft))
        let (session, url) = StubProtocol.session(replying: 200, body: #"{"answers":{"injection":{"type":"noul","noul":1.2},"substance":{"type":"noul","noul":0.9}}}"#)
        await #expect(throws: DecisionsError.self) {
            try await DecisionsClient(session: session).send(request, to: url, secretFile: nil)
        }
    }

    @Test func networkSignInSendsTheSecretAsABearerToken() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = try ServerAPIKey.ensure(at: folder.appending(path: "api-key"))
        let (session, url) = StubProtocol.session(replying: 200, body: Self.contradicted)

        _ = try await DecisionsClient(session: session).send(Self.verifyRequest, to: url, secretFile: folder.appending(path: "api-key"))

        #expect(StubProtocol.lastRequest(to: url)?.value(forHTTPHeaderField: "Authorization") == "Bearer \(key)")
    }

    @Test func aMissingSecretFileFailsBeforeSending() async throws {
        let (session, url) = StubProtocol.session(replying: 200, body: Self.contradicted)
        await #expect(throws: DecisionsError.missingSecret) {
            try await DecisionsClient(session: session).send(Self.verifyRequest, to: url, secretFile: URL(filePath: "/nonexistent/api-key"))
        }
        #expect(StubProtocol.lastRequest(to: url) == nil)
    }

    @Test func httpErrorsKeepTheirStatusAndMessage() async throws {
        let (refused, refusedURL) = StubProtocol.session(replying: 401, body: #"{"error":{"message":"Invalid API Key"}}"#)
        await #expect(throws: DecisionsError.unauthorized) {
            try await DecisionsClient(session: refused).send(Self.verifyRequest, to: refusedURL, secretFile: nil)
        }
        let (failing, failingURL) = StubProtocol.session(replying: 400, body: #"{"error":{"message":"locate is not supported"}}"#)
        await #expect(throws: DecisionsError.server(status: 400, message: "locate is not supported")) {
            try await DecisionsClient(session: failing).send(Self.verifyRequest, to: failingURL, secretFile: nil)
        }
    }
}
