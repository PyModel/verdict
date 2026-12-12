import SwiftUI
import VerdictApplication
import VerdictDomain

enum AgentProbe: Equatable {
    case connected(Duration)
    case failed(String)

    static func run(using gateway: any DecisionsGateway, timeout: Duration = .seconds(60)) async throws -> Self {
        let request = DecisionRequest(
            state: ["content": .text("The parcel arrived on Tuesday.")],
            questions: [.substance]
        )
        do {
            try Task.checkCancellation()
            let response = try await withThrowingTaskGroup(of: DecisionResponse.self) { group in
                group.addTask { try await gateway.send(request) }
                group.addTask {
                    try await Task.sleep(for: timeout)
                    throw DecisionsError.timedOut
                }
                defer { group.cancelAll() }
                guard let first = try await group.next() else { throw CancellationError() }
                return first
            }
            try Task.checkCancellation()
            guard case .noul(let probability, _) = response.answer(DecisionQuestion.substance.key)?.outcome,
                  (0...1).contains(probability) else {
                throw DecisionsError.invalidResponse("Missing or invalid sample answer.")
            }
            return .connected(response.requestTime)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            return .failed(message(for: error as? DecisionsError))
        }
    }

    private static func message(for error: DecisionsError?) -> String {
        switch error {
        case .unauthorized, .missingSecret: "Check the API key or password in Connection settings."
        case .server(let status, _): "The server returned HTTP \(status). Check the server log."
        case .timedOut: "The server timed out. Check the model status before trying again."
        case .unreachable: "Check that Verdict is running on the configured port."
        case .invalidResponse, .tooLarge, .inputTooLong: "The server returned an invalid answer. Check the model and port."
        case nil: "Check the server log for details."
        }
    }
}

struct AgentConnectionCheck: View {
    let supervisor: ServerSupervisor
    let gateway: any DecisionsGateway
    @State private var testID: UUID?
    @State private var result: AgentProbe?

    private var detail: String {
        guard supervisor.state.isReady else { return "Start Verdict and wait for the model to be ready." }
        if testID != nil { return "Waiting for the local model…" }
        switch result {
        case .connected(let duration):
            return "Verdict answered in \(RuntimeFormat.milliseconds(duration)). Test your agent separately."
        case .failed(let message):
            return "Test failed. \(message)"
        case nil:
            return "Send a sample to /v1/decisions on this Mac. This wakes an idle model."
        }
    }

    var body: some View {
        ControlCard {
            ControlRow("Local Decisions API", detail: detail) {
                if testID != nil {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { reset() }
                } else {
                    Button("Test Connection") {
                        result = nil
                        testID = UUID()
                    }
                    .disabled(!supervisor.state.isReady)
                }
            }
        }
        .task(id: testID) { [testID] in
            guard let testID else { return }
            let outcome = try? await AgentProbe.run(using: gateway)
            guard !Task.isCancelled, self.testID == testID else { return }
            result = outcome
            self.testID = nil
        }
        .onChange(of: supervisor.config) { reset() }
        .onChange(of: supervisor.state) { reset() }
        .onDisappear { reset() }
    }

    private func reset() {
        testID = nil
        result = nil
    }
}
