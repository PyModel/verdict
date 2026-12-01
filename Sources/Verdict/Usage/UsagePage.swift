import SwiftUI
import VerdictApplication
import VerdictDomain

struct UsagePage: View {
    static let refreshInterval: Duration = .seconds(5)

    @Bindable var model: UsageModel
    let connectAgent: () -> Void

    @State private var metric = UsageMetric.requests

    private var subtitle: String {
        guard let last = model.lastRequest else { return "Requests from your coding agents" }
        return "Last request \(last.formatted(.relative(presentation: .named)))"
    }

    var body: some View {
        Group {
            if model.hasRequests {
                ScrollView {
                    VStack(alignment: .leading, spacing: DashboardMetrics.large) {
                        Picker("Time Range", selection: $model.range) {
                            ForEach(UsageRange.allCases) { range in
                                Text(range.title).tag(range)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        UsageSummaryRow(summary: model.snapshot.summary)
                        if model.snapshot.isEmpty {
                            ContentUnavailableView("No Requests in This Range", systemImage: "calendar", description: Text("Pick a longer range to see earlier requests."))
                                .frame(height: 220)
                        } else {
                            UsageCard(title: "Activity") {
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
                                ActivityChart(snapshot: model.snapshot, order: model.agentOrder, metric: metric)
                            }
                            UsageCard(title: "Agents") {
                                AgentUsageTable(agents: model.snapshot.agents, order: model.agentOrder)
                            }
                        }
                        UsageCard(title: "Recent Requests") {
                            RecentRequestsTable(requests: model.recent)
                        }
                    }
                    .padding(DashboardMetrics.inset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if model.hasLoaded {
                ContentUnavailableView {
                    Label("No Agent Requests Yet", systemImage: "chart.bar.xaxis")
                } description: {
                    Text(model.readError ?? "When Claude Code, Codex or another agent calls Verdict, each request shows up here: who asked, how long it took and how many tokens it used. Prompts are never saved.")
                } actions: {
                    Button("Connect an Agent…", action: connectAgent)
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Overview")
        .navigationSubtitle(subtitle)
        .task {
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: Self.refreshInterval)
            }
        }
    }
}
