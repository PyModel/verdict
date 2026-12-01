import Charts
import SwiftUI
import VerdictDomain

struct ActivitySegment: Identifiable, Equatable {
    let start: Date
    let agent: String
    let value: Int
    let low: Double
    let high: Double

    var id: String { "\(start.timeIntervalSinceReferenceDate)|\(agent)" }

    static func stack(_ buckets: [UsageBucket], order: [String], metric: UsageMetric) -> [ActivitySegment] {
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let columns = Dictionary(grouping: buckets.filter { metric.value($0) > 0 }, by: \.start)
        let tallest = columns.values.map { $0.reduce(0) { $0 + metric.value($1) } }.max() ?? 0
        let gap = Double(tallest) * 0.012
        return columns.keys.sorted().flatMap { start in
            let column = columns[start, default: []].sorted { (rank[$0.agent] ?? .max, $0.agent) < (rank[$1.agent] ?? .max, $1.agent) }
            var base = 0.0
            return column.enumerated().map { index, bucket in
                let value = Double(metric.value(bucket))
                let top = base + value
                let high = index == column.count - 1 ? top : max(base + value / 2, top - gap)
                defer { base = top }
                return ActivitySegment(start: start, agent: bucket.agent, value: metric.value(bucket), low: base, high: high)
            }
        }
    }

    static func tooltipOpensLeading(at start: Date, in domain: ClosedRange<Date>) -> Bool {
        start >= domain.lowerBound.addingTimeInterval(domain.upperBound.timeIntervalSince(domain.lowerBound) / 2)
    }

    static func peak(_ buckets: [UsageBucket], metric: UsageMetric) -> (start: Date, total: Int)? {
        Dictionary(grouping: buckets, by: \.start)
            .map { (start: $0.key, total: $0.value.reduce(0) { $0 + metric.value($1) }) }
            .filter { $0.total > 0 }
            .max { ($0.total, $1.start) < ($1.total, $0.start) }
    }
}

struct ActivityChart: View {
    let snapshot: UsageSnapshot
    let order: [String]
    let metric: UsageMetric
    let highlighted: String?

    @State private var selection: Date?

    private var visibleAgents: [String] {
        order.filter { agent in snapshot.agents.contains { $0.agent == agent } }
    }

    private var segments: [ActivitySegment] {
        ActivitySegment.stack(snapshot.buckets, order: order, metric: metric)
    }

    private var selectedStart: Date? {
        guard let selection else { return nil }
        let start = Calendar.current.dateInterval(of: snapshot.range.bucket, for: selection)?.start
        return snapshot.buckets.contains { $0.start == start && metric.value($0) > 0 } ? start : nil
    }

    var body: some View {
        Chart {
            if let start = selectedStart {
                RectangleMark(x: .value("Selected", start, unit: snapshot.range.bucket))
                    .foregroundStyle(.primary.opacity(0.05))
                    .clipShape(.rect(cornerRadius: 6))
            }
            ForEach(segments) { segment in
                BarMark(
                    x: .value("Time", segment.start, unit: snapshot.range.bucket),
                    yStart: .value(metric.axisLabel, segment.low),
                    yEnd: .value(metric.axisLabel, segment.high),
                    width: .ratio(0.55)
                )
                .foregroundStyle(by: .value("Agent", segment.agent))
                .cornerRadius(3)
                .opacity(highlighted == nil || highlighted == segment.agent ? 1 : 0.22)
            }
            if let start = selectedStart, let top = segments.last(where: { $0.start == start }) {
                BarMark(
                    x: .value("Selected", start, unit: snapshot.range.bucket),
                    yStart: .value(metric.axisLabel, top.low),
                    yEnd: .value(metric.axisLabel, top.high),
                    width: .ratio(0.55)
                )
                .foregroundStyle(.clear)
                .annotation(
                    position: ActivitySegment.tooltipOpensLeading(at: start, in: snapshot.domain) ? .leading : .trailing,
                    alignment: .top,
                    spacing: 8,
                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                ) {
                    ActivityTooltip(
                        start: start,
                        range: snapshot.range,
                        segments: segments.filter { $0.start == start }.reversed(),
                        order: order,
                        metric: metric
                    )
                }
            }
        }
        .chartForegroundStyleScale(domain: visibleAgents, range: visibleAgents.map { UsagePalette.color(for: $0, in: order) })
        .chartLegend(.hidden)
        .chartXScale(domain: snapshot.domain)
        .chartXSelection(value: $selection)
        .chartXAxis {
            AxisMarks(values: .stride(by: snapshot.range.bucket, count: axisStride)) { _ in
                AxisValueLabel(format: snapshot.range == .day ? .dateTime.hour() : .dateTime.month(.abbreviated).day(), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: value.index == 0 ? [] : [3, 3]))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(number, format: .number.notation(.compactName).precision(.fractionLength(0)))
                    }
                }
            }
        }
        .animation(.smooth(duration: 0.25), value: highlighted)
        .animation(.smooth(duration: 0.25), value: metric)
        .frame(height: 200)
    }

    private var axisStride: Int {
        switch snapshot.range {
        case .day: 3
        case .week: 1
        case .month: 5
        case .all: max(1, Calendar.current.dateComponents([.day], from: snapshot.domain.lowerBound, to: snapshot.domain.upperBound).day.map { $0 / 7 } ?? 1)
        }
    }
}

private struct ActivityTooltip: View {
    let start: Date
    let range: UsageRange
    let segments: [ActivitySegment]
    let order: [String]
    let metric: UsageMetric

    private var total: Int { segments.reduce(0) { $0 + $1.value } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: DashboardMetrics.medium) {
                Text(start, format: range == .day ? .dateTime.month(.abbreviated).day().hour() : .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 0)
                Text("\(total.formatted()) \(metric.axisLabel.lowercased())")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            Divider().overlay(.white.opacity(0.12))
            ForEach(segments) { segment in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(UsagePalette.color(for: segment.agent, in: order))
                        .frame(width: 8, height: 8)
                    Text(segment.agent)
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: DashboardMetrics.medium)
                    Text(segment.value, format: .number)
                        .fontWeight(.semibold)
                }
                .font(.caption)
            }
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minWidth: 180)
        .background(Color(white: 0.11).opacity(0.95), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.1), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
        .environment(\.colorScheme, .dark)
    }
}

struct ActivityLegend: View {
    let agents: [String]
    let order: [String]
    @Binding var selected: String?
    @Binding var hovered: String?

    var body: some View {
        HStack(spacing: DashboardMetrics.small) {
            ForEach(agents, id: \.self) { agent in
                let isSelected = selected == agent
                let focus = hovered ?? selected
                Button {
                    selected = isSelected ? nil : agent
                } label: {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(UsagePalette.color(for: agent, in: order))
                            .frame(width: 9, height: 9)
                        Text(agent)
                            .lineLimit(1)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 5))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .opacity(focus == nil || focus == agent ? 1 : 0.4)
                .onHover { inside in
                    if inside { hovered = agent } else if hovered == agent { hovered = nil }
                }
                .help(isSelected ? "Show every agent" : "Show only \(agent)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(.smooth(duration: 0.15), value: hovered)
    }
}
