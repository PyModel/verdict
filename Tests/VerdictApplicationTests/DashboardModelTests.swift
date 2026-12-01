import Foundation
import Testing
import VerdictDomain
@testable import VerdictApplication

@MainActor
struct DashboardModelTests {
    nonisolated static func response(_ choice: String) -> DecisionResponse {
        let question = DecisionQuestion.relation
        let selected = question.options.first { $0.key == choice }!
        let rows = question.options.map {
            DecisionResponse.Row(key: $0.key, title: $0.title, probability: $0.key == choice ? 1 : 0, tone: $0.tone)
        }
        return DecisionResponse(
            answers: [.init(question: question, outcome: .choice(selected: selected, probability: 1, distribution: rows))],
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
        let firstStarted = AsyncGate()
        let releaseFirst = AsyncGate()
        let firstReturned = AsyncGate()
        let model = DashboardModel { _ in
            if await calls.next() == 1 {
                await firstStarted.open()
                await releaseFirst.wait()
                await firstReturned.open()
                return Self.response("supports")
            }
            return Self.response("contradicts")
        }
        Self.ready(model)

        model.start(.verify)
        await firstStarted.wait()
        model.start(.verify)
        try await Self.waitUntil { Self.choice(of: model.run(for: .verify)) == "contradicts" }
        await releaseFirst.open()
        await firstReturned.wait()
        await Task.yield()
        await Task.yield()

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
        let started = AsyncGate()
        let model = DashboardModel { _ in
            await started.open()
            try await Task.sleep(for: .seconds(5))
            return Self.response("supports")
        }
        Self.ready(model)
        model.start(.verify)
        await started.wait()
        model.cancel(.verify)
        try await Self.waitUntil { model.run(for: .verify) == .idle }
        #expect(model.run(for: .verify) == .idle)
    }

    @Test func theDashboardOpensOnTheOverviewWithVerifyAsTheDefaultMode() {
        let model = DashboardModel { _ in throw CancellationError() }
        #expect(model.destination == .usage)
        #expect(model.mode == .verify)
        model.mode = .gate
        model.destination = .server
        #expect(model.mode == .gate)
        #expect(model.destination == .server)
        model.mode = .screen
        #expect(model.destination == .decision(.screen))
    }

    @Test func serverDecisionsGatewayResolvesBearerTokenAndRefusesMissingSecret() async throws {
        let transport = FakeDecisionsTransport(response: Self.response("supports"))
        let secrets = InMemorySecretStore()
        var draft = VerificationDraft()
        draft.claim = "c"
        draft.evidence = "e"
        let request = try #require(VerificationMode.verify.request(from: draft))

        let missingGateway = ServerDecisionsGateway(
            resolveConfig: { ServerConfig(port: .default, modelPath: "/m.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey) },
            secretStore: secrets,
            transport: transport
        )
        await #expect(throws: DecisionsError.missingSecret) {
            try await missingGateway.send(request)
        }
        #expect(transport.endpoints.isEmpty)

        let key = try secrets.ensureAPIKey()
        _ = try await missingGateway.send(request)
        #expect(transport.endpoints.last == DecisionEndpoint(url: URL(string: "http://127.0.0.1:8012/v1/decisions")!, bearerToken: key))
    }
}

actor Counter {
    private var value = 0

    func next() -> Int {
        value += 1
        return value
    }
}

actor AsyncGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func open() {
        guard !isOpen else { return }
        isOpen = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.resume()
        }
    }

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
}
