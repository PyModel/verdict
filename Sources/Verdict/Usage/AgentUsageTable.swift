import SwiftUI
import VerdictDomain

enum AgentSortKey: String, CaseIterable {
    case requests
    case success
    case median
    case tokens

    var title: LocalizedStringKey {
        switch self {
        case .requests: "Requests"
        case .success: "Success"
        case .median: "Median"
        case .tokens: "Tokens"
        }
    }

    var startsAscending: Bool { self == .median }

    func sorted(_ agents: [AgentUsage], ascending: Bool) -> [AgentUsage] {
        agents.sorted { first, second in
            let lhs = key(first)
            let rhs = key(second)
            if lhs == rhs { return first.agent < second.agent }
            return ascending ? lhs < rhs : lhs > rhs
        }
    }

    private func key(_ agent: AgentUsage) -> Double {
        switch self {
        case .requests: Double(agent.requests)
        case .success: agent.successRate
        case .median: Double(agent.medianMilliseconds ?? .max)
        case .tokens: Double(agent.tokens)
        }
    }
}

enum SuccessBadge {
    static let healthyRate = 0.9

    static func tint(for rate: Double) -> Color {
        if rate >= 0.96 { return .green }
        if rate >= healthyRate { return .secondary }
        return .orange
    }
}

struct AgentUsageTable: View {
    static let numberWidth: CGFloat = 76

    let agents: [AgentUsage]
    let order: [String]
    @Binding var selected: String?
    @Binding var hovered: String?

    @State private var sortKey = AgentSortKey.requests
    @State private var ascending = false

    private var total: Int { max(agents.reduce(0) { $0 + $1.requests }, 1) }
    private var largest: Int { max(agents.map(\.requests).max() ?? 0, 1) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            let rows = sortKey.sorted(agents, ascending: ascending)
            ForEach(rows) { agent in
                row(agent)
                if agent.id != rows.last?.id {
                    Divider().opacity(0.6)
                }
            }
        }
        .animation(.smooth(duration: 0.2), value: sortKey)
        .animation(.smooth(duration: 0.2), value: ascending)
    }

    private var header: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Text("Agent").frame(minWidth: 150, alignment: .leading)
            Text("Share").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(AgentSortKey.allCases, id: \.self) { key in
                Button {
                    if sortKey == key { ascending.toggle() } else { sortKey = key; ascending = key.startsAscending }
                } label: {
                    HStack(spacing: 2) {
                        Text(key.title)
                        if sortKey == key {
                            Image(systemName: ascending ? "arrow.up" : "arrow.down")
                                .font(.caption2.weight(.bold))
                        }
                    }
                    .foregroundStyle(sortKey == key ? .primary : .secondary)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .frame(width: Self.numberWidth, alignment: .trailing)
                .help("Sort by \(key.rawValue)")
            }
        }
        .font(.caption2.weight(.semibold))
        .textCase(.uppercase)
        .tracking(0.6)
        .foregroundStyle(.secondary)
        .padding(.horizontal, DashboardMetrics.small)
        .padding(.bottom, 6)
    }

    private func row(_ agent: AgentUsage) -> some View {
        let isSelected = selected == agent.agent
        let focus = hovered ?? selected
        let tint = UsagePalette.color(for: agent.agent, in: order)
        return Button {
            selected = isSelected ? nil : agent.agent
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                AgentLabel(name: agent.agent, icon: agent.icon)
                    .fontWeight(.medium)
                    .frame(minWidth: 150, alignment: .leading)
                HStack(spacing: DashboardMetrics.small) {
                    Text((Double(agent.requests) / Double(total)).formatted(.percent.precision(.fractionLength(1))))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                    ShareBar(fraction: Double(agent.requests) / Double(largest), tint: tint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(agent.requests, format: .number)
                    .fontWeight(.semibold)
                    .frame(width: Self.numberWidth, alignment: .trailing)
                successBadge(agent.successRate)
                    .frame(width: Self.numberWidth, alignment: .trailing)
                Text(agent.medianMilliseconds.map(RequestTiming.format) ?? "–")
                    .foregroundStyle(.secondary)
                    .frame(width: Self.numberWidth, alignment: .trailing)
                Text(agent.tokens, format: .number.notation(.compactName))
                    .fontWeight(.medium)
                    .frame(width: Self.numberWidth, alignment: .trailing)
            }
            .monospacedDigit()
            .padding(.horizontal, DashboardMetrics.small)
            .padding(.vertical, 7)
            .background(rowBackground(selected: isSelected, hovered: hovered == agent.agent), in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(focus == nil || focus == agent.agent ? 1 : 0.52)
        .onHover { inside in
            if inside { hovered = agent.agent } else if hovered == agent.agent { hovered = nil }
        }
        .help(isSelected ? "Show every agent" : "Show only \(agent.agent)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func rowBackground(selected: Bool, hovered: Bool) -> AnyShapeStyle {
        if selected { return AnyShapeStyle(.quaternary) }
        if hovered { return AnyShapeStyle(.quinary) }
        return AnyShapeStyle(.clear)
    }

    private func successBadge(_ rate: Double) -> some View {
        let tint = SuccessBadge.tint(for: rate)
        return Text(rate, format: .percent.precision(.fractionLength(0)))
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: .rect(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(tint.opacity(0.25), lineWidth: 0.5)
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
        .frame(minWidth: 90, maxWidth: .infinity)
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
