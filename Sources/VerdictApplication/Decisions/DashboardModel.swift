import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class DashboardModel {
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
    private(set) var drafts: [VerificationMode: VerificationDraft] = [:]
    public private(set) var runs: [VerificationMode: RunState] = [:]

    public struct SavedRun: Identifiable {
        public let id = UUID()
        public let mode: VerificationMode
        public let run: CompletedRun
    }

    public private(set) var savedRuns: [SavedRun] = []

    public func keepResult(_ mode: VerificationMode) {
        guard case .finished(let run) = run(for: mode) else { return }
        savedRuns.removeAll { $0.run == run && $0.mode == mode }
        savedRuns.insert(SavedRun(mode: mode, run: run), at: 0)
        savedRuns = Array(savedRuns.prefix(5))
    }

    public func clearSavedRuns() {
        savedRuns.removeAll()
    }

    public func restore(_ item: SavedRun) {
        cancel(item.mode)
        drafts[item.mode] = item.run.draft
        runs[item.mode] = .finished(item.run)
        mode = item.mode
    }

    public let gateway: any DecisionsGateway
    private var tasks: [VerificationMode: Task<Void, Never>] = [:]
    private var runIDs: [VerificationMode: UUID] = [:]

    public init(gateway: any DecisionsGateway) {
        self.gateway = gateway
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

    @discardableResult
    public func start(_ mode: VerificationMode) -> Task<Void, Never>? {
        let draft = draft(for: mode)
        guard let request = mode.request(from: draft) else { return nil }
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
        return tasks[mode]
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
