import Foundation
import Observation

@MainActor
@Observable
public final class DashboardModel {
    public typealias Send = @Sendable (DecisionRequest) async throws -> DecisionResponse

    public var destination: DashboardDestination = .decision(.verify) {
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

    private let send: Send
    private var tasks: [VerificationMode: Task<Void, Never>] = [:]
    private var runIDs: [VerificationMode: UUID] = [:]

    public init(send: @escaping Send) {
        self.send = send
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
        let send = send
        tasks[mode] = Task { [weak self] in
            let outcome: RunState
            do {
                let response = try await send(request)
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

    private func finish(_ mode: VerificationMode, id: UUID, with outcome: RunState) {
        guard runIDs[mode] == id else { return }
        runs[mode] = outcome
        tasks[mode] = nil
    }
}
