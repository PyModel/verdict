import Foundation
import Testing
import VerdictDomain
@testable import Verdict

struct AgentProbeTests {
    private struct Gateway: DecisionsGateway {
        let reply: @Sendable () throws -> DecisionResponse

        func send(_ request: DecisionRequest) async throws -> DecisionResponse {
            #expect(request.state == ["content": .text("The parcel arrived on Tuesday.")])
            #expect(request.questions == [.substance])
            #expect(request.images.isEmpty)
            return try reply()
        }
    }

    @Test func checksTheAnswerWithoutRequiringAnExpectedPrediction() async throws {
        let gateway = Gateway {
            try DecisionResponse.validated(
                Data(#"{"answers":{"substance":{"type":"noul","noul":0.01}}}"#.utf8),
                for: [.substance], requestTime: .milliseconds(93)
            )
        }
        #expect(try await AgentProbe.run(using: gateway) == .connected(.milliseconds(93)))
    }

    @Test func rejectsIncompleteResponses() async throws {
        let gateway = Gateway {
            DecisionResponse(answers: [], model: nil, inputTokens: nil, requestTime: .zero, rawJSON: "{}")
        }
        guard case .failed = try await AgentProbe.run(using: gateway) else {
            Issue.record("Missing answers passed the agent connection check.")
            return
        }
    }

    @Test(arguments: [
        DecisionsError.unauthorized, .missingSecret, .server(status: 503, message: "private-data"),
        .unreachable("private-data"), .invalidResponse("private-data"), .timedOut
    ])
    func failuresNeverShowArbitraryServerText(_ error: DecisionsError) async throws {
        let gateway = Gateway { throw error }
        guard case .failed(let hint) = try await AgentProbe.run(using: gateway) else {
            Issue.record("A failed request passed the agent connection check.")
            return
        }
        #expect(!hint.isEmpty)
        #expect(!hint.contains("private-data"))
    }

    @Test func aStalledRequestTimesOutAndCancelsTheGateway() async throws {
        struct Stalled: DecisionsGateway {
            func send(_ request: DecisionRequest) async throws -> DecisionResponse {
                try await Task.sleep(for: .seconds(60))
                throw DecisionsError.unreachable("Test gateway did not receive cancellation.")
            }
        }
        let result = try await AgentProbe.run(using: Stalled(), timeout: .zero)
        guard case .failed(let message) = result else {
            Issue.record("A stalled gateway passed the agent connection check.")
            return
        }
        #expect(message.contains("timed out"))
    }

    @Test func propagatesCancellation() async {
        await #expect(throws: CancellationError.self) {
            try await AgentProbe.run(using: Gateway { throw CancellationError() })
        }
    }
}
