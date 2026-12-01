import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class UsageModel {
    public static let recentLimit = 200

    public var range = UsageRange.week {
        didSet { rebuild() }
    }

    public var selectedAgent: String? {
        didSet { rebuild() }
    }

    public private(set) var snapshot = UsageSnapshot(requests: [], range: .week)
    public private(set) var focus = UsageSnapshot(requests: [], range: .week)
    public private(set) var recent: [AgentRequest] = []
    public private(set) var agentOrder: [String] = []
    public private(set) var hasRequests = false
    public private(set) var readError: String?
    public private(set) var hasLoaded = false

    @ObservationIgnored private let reader: any RequestLogReader
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var stamp: LogStamp?
    @ObservationIgnored private var requests: [AgentRequest] = []

    public init(reader: any RequestLogReader, now: @escaping @Sendable () -> Date = { .now }) {
        self.reader = reader
        self.now = now
    }

    public var lastRequest: Date? { requests.last?.time }

    public var focusedRecent: [AgentRequest] {
        guard let selectedAgent else { return recent }
        return recent.filter { $0.agent == selectedAgent }
    }

    public func refresh() async {
        defer { hasLoaded = true }
        do {
            guard let result = try await Self.read(using: reader, since: stamp) else {
                rebuild()
                return
            }
            stamp = result.stamp
            readError = nil
            requests = result.requests
            agentOrder = AgentOrder.byFirstAppearance(requests)
            hasRequests = !requests.isEmpty
            recent = Array(requests.suffix(Self.recentLimit).reversed())
            rebuild()
        } catch {
            readError = error.localizedDescription
        }
    }

    private func rebuild() {
        if let selectedAgent, !agentOrder.contains(selectedAgent) {
            self.selectedAgent = nil
            return
        }
        let date = now()
        let next = UsageSnapshot(requests: requests, range: range, now: date)
        if next != snapshot { snapshot = next }
        let focused = selectedAgent.map { UsageSnapshot(requests: requests, range: range, agent: $0, now: date) } ?? next
        if focused != focus { focus = focused }
    }

    @concurrent
    private nonisolated static func read(using reader: any RequestLogReader, since stamp: LogStamp?) async throws -> RequestLogReadResult? {
        try reader.readRequestsIfChanged(since: stamp)
    }
}
