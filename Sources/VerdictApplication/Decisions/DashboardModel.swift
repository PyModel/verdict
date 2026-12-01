import Foundation
import Observation
import VerdictDomain

public struct ClosureDecisionsGateway: DecisionsGateway {
    private let handler: @Sendable (DecisionRequest) async throws -> DecisionResponse

    public init(_ handler: @escaping @Sendable (DecisionRequest) async throws -> DecisionResponse) {
        self.handler = handler
    }

    public func send(_ request: DecisionRequest) async throws -> DecisionResponse {
        try await handler(request)
    }
}

public struct ServerDecisionsGateway: DecisionsGateway {
    private let resolveConfig: @Sendable () async -> ServerConfig
    private let secretStore: any NetworkSecretStore
    private let transport: any DecisionsTransport

    public init(
        resolveConfig: @escaping @Sendable () async -> ServerConfig,
        secretStore: any NetworkSecretStore,
        transport: any DecisionsTransport
    ) {
        self.resolveConfig = resolveConfig
        self.secretStore = secretStore
        self.transport = transport
    }

    public func send(_ request: DecisionRequest) async throws -> DecisionResponse {
        let config = await resolveConfig()
        let token: String?
        switch config.networkBinding.secretKind {
        case .none:
            token = nil
        case .some(let secretKind):
            do {
                token = try secretStore.readSecret(for: secretKind)
            } catch {
                throw DecisionsError.missingSecret
            }
        }
        return try await transport.send(request, to: DecisionEndpoint(url: config.decisionsURL, bearerToken: token))
    }
}

@MainActor
@Observable
public final class DashboardModel {
    public typealias Send = @Sendable (DecisionRequest) async throws -> DecisionResponse

    public var destination: DashboardDestination = .usage {
        didSet {
            if let mode = destination.mode {
                lastMode = mode
            }
        }
    }

    public var mode: VerificationMode {
        get { destination.mode ?? lastMode }
        set { destination = .decision(newValue) }
    }

    private var lastMode: VerificationMode = .verify
    public private(set) var drafts: [VerificationMode: VerificationDraft] = [:]
    public private(set) var runs: [VerificationMode: RunState] = [:]

    private let gateway: any DecisionsGateway
    private var tasks: [VerificationMode: Task<Void, Never>] = [:]
    private var runIDs: [VerificationMode: UUID] = [:]

    public init(gateway: any DecisionsGateway) {
        self.gateway = gateway
    }

    public convenience init(send: @escaping Send) {
        self.init(gateway: ClosureDecisionsGateway(send))
    }

    public func draft(for mode: VerificationMode) -> VerificationDraft {
        drafts[mode] ?? VerificationDraft()
    }

    public subscript(draft mode: VerificationMode) -> VerificationDraft {
        get { draft(for: mode) }
        set { drafts[mode] = newValue }
    }

    public func run(for mode: VerificationMode) -> RunState {
        runs[mode] ?? .idle
    }

    public func canRun(_ mode: VerificationMode) -> Bool {
        mode.request(from: draft(for: mode)) != nil
    }

    public func isStale(_ mode: VerificationMode) -> Bool {
        guard case .finished(let completed) = run(for: mode) else { return false }
        return completed.draft != draft(for: mode)
    }

    public func start(_ mode: VerificationMode) {
        let draft = draft(for: mode)
        guard let request = mode.request(from: draft) else { return }
        tasks[mode]?.cancel()
        let id = UUID()
        runIDs[mode] = id
        runs[mode] = .running
        let gateway = gateway
        tasks[mode] = Task { [weak self] in
            let outcome: RunState
            do {
                let response = try await gateway.send(request)
                outcome = .finished(CompletedRun(response: response, draft: draft, completedAt: .now))
            } catch is CancellationError {
                return
            } catch {
                outcome = .failed(error.localizedDescription)
            }
            self?.finish(mode, id: id, with: outcome)
        }
    }

    public func cancel(_ mode: VerificationMode) {
        tasks[mode]?.cancel()
        tasks[mode] = nil
        runIDs[mode] = nil
        if run(for: mode).isRunning {
            runs[mode] = .idle
        }
    }

    public nonisolated static func encodedRequestJSON(for mode: VerificationMode, draft: VerificationDraft) -> String? {
        guard let request = mode.request(from: draft) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(request) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private func finish(_ mode: VerificationMode, id: UUID, with outcome: RunState) {
        guard runIDs[mode] == id else { return }
        runs[mode] = outcome
        tasks[mode] = nil
    }
}
