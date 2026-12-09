import SwiftUI
import VerdictApplication
import VerdictDomain

struct UsagePage: View {
    static let refreshInterval: Duration = .seconds(5)

    @Bindable var model: UsageModel
    let supervisor: ServerSupervisor
    let picker: ModelOnboardingModel
    let connectAgent: () -> Void

    @AppStorage(OnboardingConnectButton.openedKey) private var openedAgentSetup = false
    @AppStorage(OverviewSetupView.skippedKey) private var skippedSetup = false

    private var needsSetup: Bool {
        (!supervisor.state.isReady && supervisor.needsModel) || !(openedAgentSetup || model.didRecordAgentUsage)
    }

    enum Presentation {
        case setup, setupReminder, history

        init(needsSetup: Bool, skippedSetup: Bool, hasRequests: Bool) {
            if needsSetup && !skippedSetup { self = .setup }
            else if needsSetup && !hasRequests { self = .setupReminder }
            else { self = .history }
        }
    }

    private var presentation: Presentation {
        Presentation(needsSetup: needsSetup, skippedSetup: skippedSetup, hasRequests: model.hasRequests)
    }

    @State private var metric = UsageMetric.requests
    @State private var hoveredAgent: String?

    static func subtitle(for request: AgentRequest?) -> String {
        guard let request else { return "Requests from your coding agents" }
        return "Last request from \(request.agent) · \(request.time.formatted(.relative(presentation: .named)))"
    }

    private var visibleAgents: [String] {
        model.agentOrder.filter { agent in model.snapshot.agents.contains { $0.agent == agent } }
    }

    private var peak: String? {
        guard let peak = ActivitySegment.peak(model.focus.buckets, metric: metric) else { return nil }
        let date = peak.start.formatted(model.range == .day ? .dateTime.hour() : .dateTime.month(.abbreviated).day())
        return "Peak \(date) · \(peak.total.formatted(.number.notation(.compactName)))"
    }

    var body: some View {
        Group {
            if !model.hasLoaded {
                ProgressView()
            } else {
                GeometryReader { viewport in
                    let isEmptyOverview = presentation == .setupReminder
                    ScrollView {
                        overviewContent
                            .padding(DashboardMetrics.inset)
                            .frame(maxWidth: .infinity,
                                   minHeight: isEmptyOverview ? viewport.size.height * 2 / 3 : viewport.size.height,
                                   alignment: isEmptyOverview ? .center : .topLeading)
                    }
                }
            }
        }
        .navigationTitle("Overview")
        .navigationSubtitle(model.hasLoaded && presentation == .setup ? "Set up Verdict on this Mac" : Self.subtitle(for: model.recent.first))
        .task {
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
            if let error = model.readError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
            switch presentation {
            case .setup:
                OverviewSetupView(supervisor: supervisor, model: picker, connectAgent: connectAgent) { skippedSetup = true }
                if model.hasRequests {
                    DisclosureGroup("Recorded Usage") { history }
                }
            case .history:
                if needsSetup { resumeSetup }
                history
            case .setupReminder:
                ContentUnavailableView {
                    Label("No Agent Requests Yet", systemImage: "chart.bar.xaxis")
                } description: {
                    Text("New requests from your agents will appear here.")
                } actions: {
                    resumeSetup
                }
            }
        }
    }

    private var resumeSetup: some View {
        Button("Resume setup") { skippedSetup = false }
            .onboardingActions()
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            toolbar
            UsageSummaryRow(snapshot: model.focus)
            if model.snapshot.isEmpty {
                ContentUnavailableView {
                    if model.hasRequests {
                        Label("No Requests in This Range", systemImage: "calendar")
                    } else {
                        Label("No Recorded Requests", systemImage: "chart.bar.xaxis")
                    }
                } description: {
                    if model.hasRequests {
                        Text("Pick a longer range to see earlier requests.")
                    } else {
                        Text("New requests from your agents will appear here.")
                    }
                }
                .frame(height: 220)
                .frame(maxWidth: .infinity)
            } else {
                UsageCard(title: "Activity", detail: peak) {
                    Picker("Measure", selection: $metric) {
                        ForEach(UsageMetric.allCases) { metric in
                            Text(metric.title).tag(metric)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                } content: {
                    ActivityLegend(agents: visibleAgents, order: model.agentOrder, selected: $model.selectedAgent, hovered: $hoveredAgent)
                    ActivityChart(snapshot: model.focus, order: model.agentOrder, metric: metric, highlighted: hoveredAgent ?? model.selectedAgent)
                }
                UsageCard(title: "Agents", detail: "Click an agent to show only its activity") {
                    AgentUsageTable(agents: model.snapshot.agents, order: model.agentOrder, selected: $model.selectedAgent, hovered: $hoveredAgent)
                }
            }
            if !model.focusedRecent.isEmpty {
                UsageCard(title: "Recent Requests") {
                    RecentRequestsTable(requests: model.focusedRecent)
                }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: DashboardMetrics.small) {
            Picker("Time Range", selection: $model.range) {
                ForEach(UsageRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Label(rangeText, systemImage: "calendar")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .padding(.leading, DashboardMetrics.tight)
            Spacer(minLength: DashboardMetrics.small)
            if let agent = model.selectedAgent {
                Button {
                    model.selectedAgent = nil
                } label: {
                    HStack(spacing: 5) {
                        Text(agent)
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .help("Show every agent")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .animation(.smooth(duration: 0.2), value: model.selectedAgent)
    }

    private var rangeText: String {
        let lower = model.snapshot.domain.lowerBound
        let upper = model.snapshot.domain.upperBound.addingTimeInterval(-1)
        let style: Date.FormatStyle = model.range == .day ? .dateTime.month(.abbreviated).day().hour() : .dateTime.month(.abbreviated).day()
        return "\(lower.formatted(style)) – \(upper.formatted(style))"
    }
}
