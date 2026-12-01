import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct URLSessionDecisionsClientTests {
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

    @Test func aValidReplyKeepsTheServerChoiceAndEveryProbability() async throws {
        let (session, url) = StubProtocol.session(replying: 200, body: Self.contradicted)
        let response = try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url))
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
            try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url))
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
            try await URLSessionDecisionsClient(session: session).send(request, to: DecisionEndpoint(url: url))
        }
    }

    @Test func bearerTokenIsSentInAuthorizationHeader() async throws {
        let (session, url) = StubProtocol.session(replying: 200, body: Self.contradicted)
        _ = try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url, bearerToken: NetworkSecret("vk_secret")))
        #expect(StubProtocol.lastRequest(to: url)?.value(forHTTPHeaderField: "Authorization") == "Bearer vk_secret")
    }

    @Test func httpErrorsKeepTheirStatusAndMessage() async throws {
        let (refused, refusedURL) = StubProtocol.session(replying: 401, body: #"{"error":{"message":"Invalid API Key"}}"#)
        await #expect(throws: DecisionsError.unauthorized) {
            try await URLSessionDecisionsClient(session: refused).send(Self.verifyRequest, to: DecisionEndpoint(url: refusedURL))
        }
        let (failing, failingURL) = StubProtocol.session(replying: 400, body: #"{"error":{"message":"locate is not supported"}}"#)
        await #expect(throws: DecisionsError.server(status: 400, message: "locate is not supported")) {
            try await URLSessionDecisionsClient(session: failing).send(Self.verifyRequest, to: DecisionEndpoint(url: failingURL))
        }
    }

    @Test(arguments: [
        (500, #"{"error":{"code":500,"message":"input (37399 tokens) is too large to process. increase the physical batch size (current batch size: 32768)","type":"server_error"}}"#, 37_399, 32_768),
        (400, #"{"error":{"code":400,"message":"request (70000 tokens) exceeds the available context size (65536 tokens), try increasing it","type":"exceed_context_size_error","n_prompt_tokens":70000,"n_ctx":65536}}"#, 70_000, 65_536),
    ])
    func anInputOverTheServerLimitNamesBothSizes(status: Int, body: String, tokens: Int, limit: Int) async throws {
        let (session, url) = StubProtocol.session(replying: status, body: body)
        await #expect(throws: DecisionsError.inputTooLong(tokens: tokens, limit: limit)) {
            try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url))
        }
    }

    @Test func aContextErrorWithoutSizesKeepsTheServerMessage() async throws {
        let body = #"{"error":{"code":400,"message":"the question and its options (40000 tokens) are too large to process. increase the batch size (current batch size: 32768)","type":"invalid_request_error"}}"#
        let (session, url) = StubProtocol.session(replying: 400, body: body)
        await #expect(throws: DecisionsError.server(status: 400, message: "the question and its options (40000 tokens) are too large to process. increase the batch size (current batch size: 32768)")) {
            try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url))
        }
    }

    @Test func aReplyLargerThanTheCapIsRefused() async throws {
        let body = String(repeating: "x", count: URLSessionDecisionsClient.maxResponseBytes + 1)
        let (session, url) = StubProtocol.session(replying: 200, body: body)
        await #expect(throws: DecisionsError.tooLarge) {
            try await URLSessionDecisionsClient(session: session).send(Self.verifyRequest, to: DecisionEndpoint(url: url))
        }
    }
}
