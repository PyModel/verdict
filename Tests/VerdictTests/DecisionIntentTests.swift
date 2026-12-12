import AppIntents
import Foundation
import Testing
import VerdictDomain
@testable import Verdict

struct DecisionIntentTests {
    private struct Gateway: DecisionsGateway {
        let reply: @Sendable (DecisionRequest) throws -> DecisionResponse

        func send(_ request: DecisionRequest) async throws -> DecisionResponse {
            try reply(request)
        }
    }

    @MainActor
    @Test func usesTheConfiguredModelOnlyWhenReady() async throws {
        let gateway = Gateway { request in
            #expect(request.state == ["content": .text("A green apple")])
            let question = try #require(request.questions.first)
            #expect(request.questions.count == 1)
            #expect(question.key == "q1")
            #expect(question.kind == .noul)
            #expect(question.instructions.hasPrefix("Is it green?"))
            return try DecisionResponse.validated(
                Data(#"{"answers":{"q1":{"type":"noul","noul":0.95}}}"#.utf8),
                for: request.questions, requestTime: .milliseconds(20)
            )
        }
        let intent = DecisionIntent()
        intent.text = "A green apple"
        intent.question = "Is it green?"
        DecisionIntent.configure(gateway: gateway) { false }
        await #expect(throws: DecisionIntent.Failure.self) { try await intent.perform() }
        DecisionIntent.configure(gateway: gateway) { true }
        let output = try #require(try await intent.perform().value)
        let data = try #require(JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
        let answers = try #require(data["answers"] as? [String: [String: Any]])
        #expect(answers["q1"]?["noul"] as? Double == 0.95)
    }

    @Test func emptyInputsStayLocal() async {
        let gateway = Gateway { _ in
            Issue.record("Sent an empty input to Verdict.")
            throw DecisionsError.unauthorized
        }
        for (text, question) in [(" ", "Is it green?"), ("A green apple", "\n")] {
            await #expect(throws: DecisionIntent.Failure.self) {
                try await DecisionIntent.ask(text: text, question: question, using: gateway)
            }
        }
    }

    @Test func failuresProtectServerText() async throws {
        let gateway = Gateway { _ in throw DecisionsError.server(status: 503, message: "private-data") }
        do {
            _ = try await DecisionIntent.ask(text: "A green apple", question: "Is it green?", using: gateway)
            Issue.record("Missing error for rejected request.")
        } catch let error as DecisionIntent.Failure {
            #expect(error.localizedDescription.contains("503"))
            #expect(!error.localizedDescription.contains("private-data"))
        }
    }

    @Test func cancellationPropagates() async {
        await #expect(throws: CancellationError.self) {
            try await DecisionIntent.ask(text: "A green apple", question: "Is it green?", using: Gateway { _ in
                throw CancellationError()
            })
        }
    }
}
