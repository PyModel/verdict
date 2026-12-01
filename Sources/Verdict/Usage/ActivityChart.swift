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

    static let barRatio: CGFloat = 0.55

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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: Date?
    @State private var measuredTooltip: MeasuredTooltip?

    init(snapshot: UsageSnapshot, order: [String], metric: UsageMetric, highlighted: String?, selection: Date? = nil) {
        self.snapshot = snapshot
        self.order = order
        self.metric = metric
        self.highlighted = highlighted
        _selection = State(initialValue: selection)
    }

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
                    .foregroundStyle(Color.accentColor.opacity(0.07))
                    .clipShape(.rect(cornerRadius: 6))
                RuleMark(x: .value("Selected", start, unit: snapshot.range.bucket))
                    .foregroundStyle(Color.accentColor.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            ForEach(segments) { segment in
                BarMark(
                    x: .value("Time", segment.start, unit: snapshot.range.bucket),
                    yStart: .value(metric.axisLabel, segment.low),
                    yEnd: .value(metric.axisLabel, segment.high),
                    width: .ratio(ActivitySegment.barRatio)
                )
                .foregroundStyle(by: .value("Agent", segment.agent))
                .cornerRadius(3)
                .opacity(highlighted == nil || highlighted == segment.agent ? 1 : 0.22)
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
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let start = selectedStart, let anchor = proxy.plotFrame,
                   let column = columnRect(start: start, proxy: proxy, plot: geometry[anchor]) {
                    let plot = geometry[anchor]
                    let room = TooltipPlacement.room(column: column, plot: plot)
                    let size = measuredTooltip?.start == start ? measuredTooltip?.size : nil
                    let origin = TooltipPlacement.origin(column: column, size: size ?? .zero, plot: plot)
                    ActivityTooltip(
                        start: start,
                        range: snapshot.range,
                        segments: segments.filter { $0.start == start },
                        order: order,
                        metric: metric
                    )
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { measuredTooltip = MeasuredTooltip(start: start, size: $0) }
                    .frame(maxWidth: room.width, maxHeight: room.height, alignment: .topLeading)
                    .opacity(size == nil ? 0 : 1)
                    .offset(x: origin.x, y: origin.y)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .id(start)
                    .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: selectedStart)
        }
        .animation(.smooth(duration: 0.25), value: highlighted)
        .animation(.smooth(duration: 0.25), value: metric)
        .frame(height: 200)
    }

    private func columnRect(start: Date, proxy: ChartProxy, plot: CGRect) -> CGRect? {
        guard let end = Calendar.current.date(byAdding: snapshot.range.bucket, value: 1, to: start),
              let left = proxy.position(forX: start),
              let right = proxy.position(forX: end),
              let total = segments.last(where: { $0.start == start })?.high,
              let top = proxy.position(forY: total) else { return nil }
        let half = abs(right - left) * ActivitySegment.barRatio / 2
        let center = plot.minX + (left + right) / 2
        let topY = plot.minY + top
        return CGRect(x: center - half, y: topY, width: half * 2, height: max(plot.maxY - topY, 0))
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

private struct MeasuredTooltip: Equatable {
    let start: Date
    let size: CGSize
}

enum TooltipPlacement {
    static let gap: CGFloat = 14
    static let inset: CGFloat = 8
    static let minimumWidth: CGFloat = 140

    static func room(column: CGRect, plot: CGRect) -> CGSize {
        let bounds = plot.insetBy(dx: inset, dy: inset)
        let side = max(rightRoom(column, bounds), leftRoom(column, bounds))
        return CGSize(width: max(side >= minimumWidth ? side : bounds.width, 0), height: max(bounds.height, 0))
    }

    static func origin(column: CGRect, size: CGSize, plot: CGRect) -> CGPoint {
        let bounds = plot.insetBy(dx: inset, dy: inset)
        let right = rightRoom(column, bounds)
        let left = leftRoom(column, bounds)
        let x: CGFloat = if size.width <= right {
            column.maxX + gap
        } else if size.width <= left {
            column.minX - gap - size.width
        } else if max(right, left) >= minimumWidth {
            right >= left ? column.maxX + gap : column.minX - gap - size.width
        } else {
            column.maxX + gap
        }
        let y = min(max(column.minY, bounds.minY), max(bounds.minY, bounds.maxY - size.height))
        return CGPoint(x: clamp(x, bounds.minX, bounds.maxX - size.width), y: y)
    }

    private static func rightRoom(_ column: CGRect, _ bounds: CGRect) -> CGFloat {
        bounds.maxX - column.maxX - gap
    }

    private static func leftRoom(_ column: CGRect, _ bounds: CGRect) -> CGFloat {
        column.minX - gap - bounds.minX
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(value, low), max(low, high))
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
        ViewThatFits(in: [.horizontal, .vertical]) {
            card(rows: segments, compact: false).fixedSize()
            card(rows: segments, compact: true).fixedSize()
            ForEach(Array(stride(from: segments.count - 1, through: 1, by: -1)), id: \.self) { shown in
                card(rows: Array(segments.prefix(shown)), compact: true, hidden: segments.count - shown).fixedSize()
            }
            card(rows: Array(segments.prefix(1)), compact: true, hidden: segments.count - 1)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(rows: [ActivitySegment], compact: Bool, hidden: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 5) {
            HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.medium) {
                Text(start, format: range == .day ? .dateTime.month(.abbreviated).day().hour() : .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(total.formatted()) \(metric.axisLabel.lowercased())")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Divider()
                .padding(.vertical, compact ? 0 : 1)
            ForEach(rows) { segment in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(UsagePalette.color(for: segment.agent, in: order))
                        .frame(width: 8, height: 8)
                    Text(segment.agent)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: DashboardMetrics.medium)
                    Text(segment.value, format: .number)
                        .fontWeight(.semibold)
                }
                .font(compact ? .caption2 : .caption)
            }
            if hidden > 0 {
                Text("+\(hidden) more")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .monospacedDigit()
        .padding(compact ? 10 : 12)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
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
