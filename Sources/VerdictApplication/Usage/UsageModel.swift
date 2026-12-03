import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class UsageModel {
    public static let recentLimit = 200
    private static let recordedAgentUsageKey = "overview.didRecordAgentUsage"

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
    public private(set) var didRecordAgentUsage: Bool
    public private(set) var readError: String?
    public private(set) var hasLoaded = false

    public private(set) var isClearing = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private let reader: any RequestLogReader
    @ObservationIgnored private let preferences: any PreferencesStore
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var stamp: LogStamp?
    @ObservationIgnored private var requests: [AgentRequest] = []

    public init(reader: any RequestLogReader, preferences: any PreferencesStore, now: @escaping @Sendable () -> Date = { .now }) {
        self.reader = reader
        self.preferences = preferences
        self.didRecordAgentUsage = preferences.bool(forKey: Self.recordedAgentUsageKey)
        self.now = now
    }

    public var lastRequest: Date? { requests.last?.time }

    public var requestsForExport: [AgentRequest] { requests }

    public var focusedRecent: [AgentRequest] {
        guard let selectedAgent else { return recent }
        return recent.filter { $0.agent == selectedAgent }
    }

    public func refresh() async {
        guard !isClearing else { return }
        if refreshTask == nil {
            refreshTask = Task {
                await reload()
                refreshTask = nil
            }
        }
        await refreshTask?.value
    }

    public func clearUsage() async throws {
        guard !isClearing else { return }
        isClearing = true
        defer { isClearing = false }
        await refreshTask?.value
        stamp = nil
        do {
            try await Self.clear(using: reader)
        } catch {
            await reload()
            throw error
        }
        readError = nil
        replaceRequests([])
    }

    @concurrent
    private nonisolated static func clear(using reader: any RequestLogReader) async throws {
        try reader.clearRequests()
    }

    private func reload() async {
        defer { hasLoaded = true }
        do {
            guard let result = try await Self.read(using: reader, since: stamp) else {
                rebuild()
                return
            }
            stamp = result.stamp
            readError = nil
            replaceRequests(result.requests)
        } catch {
            readError = error.localizedDescription
        }
    }

    private func replaceRequests(_ rows: [AgentRequest]) {
        requests = rows
        agentOrder = AgentOrder.byFirstAppearance(rows)
        hasRequests = !rows.isEmpty
        if !didRecordAgentUsage, rows.reversed().contains(where: { $0.succeeded && CodingAgent.matching(client: $0.client) != nil }) {
            preferences.set(true, forKey: Self.recordedAgentUsageKey)
            didRecordAgentUsage = true
        }
        recent = Array(rows.suffix(Self.recentLimit).reversed())
        rebuild()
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
