import Charts
import SwiftUI
import VerdictDomain

struct ActivityChart: View {
    let snapshot: UsageSnapshot
    let order: [String]
    let metric: UsageMetric

    @State private var selection: Date?

    private var visibleAgents: [String] {
        order.filter { agent in snapshot.agents.contains { $0.agent == agent } }
    }

    private var selectedBuckets: [UsageBucket] {
        guard let selection else { return [] }
        let calendar = Calendar.current
        guard let start = calendar.dateInterval(of: snapshot.range.bucket, for: selection)?.start else { return [] }
        return snapshot.buckets.filter { $0.start == start && metric.value($0) > 0 }
    }

    var body: some View {
        Chart {
            ForEach(snapshot.buckets) { bucket in
                BarMark(
                    x: .value("Time", bucket.start, unit: snapshot.range.bucket),
                    y: .value(metric.axisLabel, metric.value(bucket)),
                    width: .ratio(0.4)
                )
                .foregroundStyle(by: .value("Agent", bucket.agent))
                .cornerRadius(2)
            }
            if let start = selectedBuckets.first?.start {
                RuleMark(x: .value("Selected", start, unit: snapshot.range.bucket))
                    .foregroundStyle(.secondary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ActivityTooltip(start: start, range: snapshot.range, buckets: selectedBuckets, order: order, metric: metric)
                    }
            }
        }
        .chartForegroundStyleScale(domain: visibleAgents, range: visibleAgents.map { UsagePalette.color(for: $0, in: order) })
        .chartLegend(.hidden)
        .chartXScale(domain: snapshot.domain)
        .chartXSelection(value: $selection)
        .chartXAxis {
            AxisMarks(values: .stride(by: snapshot.range.bucket, count: axisStride)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel(format: snapshot.range == .day ? .dateTime.hour() : .dateTime.month(.abbreviated).day(), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel {
                    if let number = value.as(Int.self) {
                        Text(number, format: .number.notation(.compactName))
                    }
                }
            }
        }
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
    let buckets: [UsageBucket]
    let order: [String]
    let metric: UsageMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(start, format: range == .day ? .dateTime.month(.abbreviated).day().hour() : .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                .font(.caption.weight(.semibold))
            ForEach(buckets) { bucket in
                HStack(spacing: 6) {
                    Circle()
                        .fill(UsagePalette.color(for: bucket.agent, in: order))
                        .frame(width: 7, height: 7)
                    Text(bucket.agent)
                    Spacer(minLength: 12)
                    Text(metric.value(bucket), format: .number)
                        .monospacedDigit()
                }
                .font(.caption)
            }
        }
        .padding(8)
        .frame(minWidth: 150)
        .background(.regularMaterial, in: .rect(cornerRadius: 8))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
    }
}
