import Foundation
import Testing
@testable import VerdictCore

@MainActor
struct DashboardModelTests {
    nonisolated static func response(_ choice: String) -> DecisionResponse {
        let question = DecisionQuestion.relation
        let rows = question.options.map { DecisionResponse.Row(key: $0.key, title: $0.title, probability: $0.key == choice ? 1 : 0) }
        return DecisionResponse(
            answers: [.init(question: question, rows: rows, choice: question.options.first { $0.key == choice })],
            model: nil,
            inputTokens: nil,
            requestTime: .milliseconds(5),
            rawJSON: "{}"
        )
    }

    static func ready(_ model: DashboardModel) {
        var draft = VerificationDraft()
        draft.claim = "Tests pass"
        draft.evidence = "1 failed"
        model[draft: .verify] = draft
    }

    static func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    static func choice(of state: RunState) -> String? {
        guard case .finished(let run) = state else { return nil }
        return run.response.answer("relation")?.choice?.key
    }

    @Test func aSlowEarlierRunNeverOverwritesANewerOne() async throws {
        let calls = Counter()
        let model = DashboardModel { _ in
            if await calls.next() == 1 {
                try? await Task.sleep(for: .milliseconds(300))
                return Self.response("supports")
            }
            return Self.response("contradicts")
        }
        Self.ready(model)

        model.start(.verify)
        try await Task.sleep(for: .milliseconds(50))
        model.start(.verify)
        try await Self.waitUntil { Self.choice(of: model.run(for: .verify)) != nil }
        try await Task.sleep(for: .milliseconds(400))

        #expect(Self.choice(of: model.run(for: .verify)) == "contradicts")
    }

    @Test func aFailedRunReplacesTheEarlierResult() async throws {
        let calls = Counter()
        let model = DashboardModel { _ in
            if await calls.next() == 1 { return Self.response("supports") }
            throw DecisionsError.timedOut
        }
        Self.ready(model)

        model.start(.verify)
        try await Self.waitUntil { !model.run(for: .verify).isRunning }
        #expect(Self.choice(of: model.run(for: .verify)) == "supports")
        model.start(.verify)
        try await Self.waitUntil { !model.run(for: .verify).isRunning }

        #expect(model.run(for: .verify) == .failed(DecisionsError.timedOut.localizedDescription))
    }

    @Test func editingTheInputsMarksTheResultStaleAndModesKeepTheirOwnState() async throws {
        let model = DashboardModel { _ in Self.response("contradicts") }
        Self.ready(model)
        model.start(.verify)
        try await Self.waitUntil { !model.run(for: .verify).isRunning }
        #expect(!model.isStale(.verify))

        var draft = model.draft(for: .verify)
        draft.evidence = "all passed"
        model[draft: .verify] = draft

        #expect(model.isStale(.verify))
        #expect(model.run(for: .gate) == .idle)
        #expect(model.draft(for: .gate) == VerificationDraft())
        #expect(!model.canRun(.gate))
    }

    @Test func cancellingStopsARunWithoutAResult() async throws {
        let model = DashboardModel { _ in
            try await Task.sleep(for: .seconds(5))
            return Self.response("supports")
        }
        Self.ready(model)
        model.start(.verify)
        model.cancel(.verify)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.run(for: .verify) == .idle)
    }
}

actor Counter {
    private var value = 0

    func next() -> Int {
        value += 1
        return value
    }
}

@MainActor
struct DashboardNavigationTests {
    @Test func theDashboardOpensOnTheOverviewWithVerifyAsTheDefaultMode() {
        let model = DashboardModel { _ in throw CancellationError() }
        #expect(model.destination == .usage)
        #expect(model.mode == .verify)
    }

    @Test func leavingTheWorkspaceKeepsTheLastModeAndAModeShortcutReturnsToIt() {
        let model = DashboardModel { _ in throw CancellationError() }
        model.mode = .gate
        model.destination = .server
        #expect(model.mode == .gate)
        #expect(model.destination == .server)
        model.mode = .screen
        #expect(model.destination == .decision(.screen))
    }
}
