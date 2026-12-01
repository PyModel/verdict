import Charts
import SwiftUI
import VerdictDomain

struct UsageCharts: View {
    let report: UsageReport
    @Binding var metric: UsageMetric

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                Picker("Measure", selection: $metric) {
                    ForEach(UsageMetric.allCases) { metric in
                        Text(metric.title).tag(metric)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Text("From the imported usage export. Agents are its API key names; Verdict's own requests are not counted here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                UsageSection(title: "By Agent") {
                    AgentTotalsChart(totals: report.totals, metric: metric)
                }
                UsageSection(title: "Per Day") {
                    DailyUsageChart(days: report.days, agents: report.totals.map(\.agent), metric: metric)
                }
                UsageSection(title: "Totals") {
                    UsageTotalsTable(totals: report.totals)
                }
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct UsageSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            Text(title)
                .font(.headline)
            content
        }
        .padding(DashboardMetrics.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
    }
}

private struct AgentTotalsChart: View {
    let totals: [UsageTotal]
    let metric: UsageMetric

    private var largest: Int {
        max(totals.map(metric.value).max() ?? 0, 1)
    }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: DashboardMetrics.medium, verticalSpacing: DashboardMetrics.medium) {
            ForEach(Array(totals.enumerated()), id: \.element.id) { index, total in
                GridRow {
                    Text(total.agent)
                        .lineLimit(1)
                    AgentBar(fraction: Double(metric.value(total)) / Double(largest), tint: UsagePalette.color(at: index))
                    Text(metric.value(total), format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct AgentBar: View {
    let fraction: Double

    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(tint)
                .frame(width: max(proxy.size.width * fraction, 4))
        }
        .frame(height: 12)
    }
}

private struct DailyUsageChart: View {
    let days: [UsageDay]
    let agents: [String]
    let metric: UsageMetric

    var body: some View {
        Chart(days) { day in
            BarMark(
                x: .value("Day", day.date, unit: .day),
                y: .value(metric.axisLabel, metric.value(day))
            )
            .foregroundStyle(by: .value("Agent", day.agent))
        }
        .chartForegroundStyleScale(domain: agents, range: agents.indices.map(UsagePalette.color))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let number = value.as(Int.self) {
                        Text(number, format: .number.notation(.compactName))
                    }
                }
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .frame(height: 260)
    }
}

private struct UsageTotalsTable: View {
    let totals: [UsageTotal]

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: DashboardMetrics.inset, verticalSpacing: DashboardMetrics.small) {
            GridRow {
                Text("Agent").gridColumnAlignment(.leading)
                Text("Requests")
                Text("Input tokens")
                Text("Output tokens")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            ForEach(totals) { total in
                GridRow {
                    Text(total.agent)
                    Text(total.requests, format: .number)
                    Text(total.inputTokens, format: .number)
                    Text(total.outputTokens, format: .number)
                }
                .monospacedDigit()
                .textSelection(.enabled)
            }
        }
    }
}
