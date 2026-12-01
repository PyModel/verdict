import SwiftUI
import VerdictDomain

struct AgentUsageTable: View {
    static let healthyRate = 0.9

    let agents: [AgentUsage]
    let order: [String]

    private var largest: Int {
        max(agents.map(\.requests).max() ?? 0, 1)
    }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: DashboardMetrics.large, verticalSpacing: DashboardMetrics.medium) {
            GridRow {
                Text("Agent")
                Text("Share")
                Text("Requests").gridColumnAlignment(.trailing)
                Text("Success").gridColumnAlignment(.trailing)
                Text("Median").gridColumnAlignment(.trailing)
                Text("Tokens").gridColumnAlignment(.trailing)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Divider()
            ForEach(agents) { agent in
                GridRow {
                    AgentLabel(name: agent.agent, icon: agent.icon)
                    ShareBar(fraction: Double(agent.requests) / Double(largest), tint: UsagePalette.color(for: agent.agent, in: order))
                    Text(agent.requests, format: .number)
                    Text(agent.successRate, format: .percent.precision(.fractionLength(0)))
                        .foregroundStyle(agent.successRate < Self.healthyRate ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                    Text(agent.medianMilliseconds.map(RequestTiming.format) ?? "–")
                    Text(agent.tokens, format: .number.notation(.compactName))
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ShareBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(tint).frame(width: max(proxy.size.width * fraction, 4))
            }
        }
        .frame(minWidth: 120, maxWidth: .infinity)
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
