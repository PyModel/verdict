import SwiftUI
import VerdictDomain

struct UsageSummaryRow: View {
    let snapshot: UsageSnapshot

    private var summary: UsageSummary { snapshot.summary }

    private var rate: String {
        let hours = snapshot.domain.upperBound.timeIntervalSince(snapshot.domain.lowerBound) / 3600
        if snapshot.range == .day {
            return (Double(summary.requests) / max(hours, 1)).formatted(.number.precision(.fractionLength(0...1))) + " / hour"
        }
        let days = max((hours / 24).rounded(), 1)
        return (Double(summary.requests) / days).formatted(.number.precision(.fractionLength(0...1))) + " / day"
    }

    private var tokensPerRequest: String {
        guard summary.requests > 0 else { return "–" }
        return (summary.inputTokens / summary.requests).formatted(.number.notation(.compactName)) + " / request"
    }

    private var successTint: Color {
        guard let rate = summary.successRate else { return .primary }
        return rate >= SuccessBadge.healthyRate ? .green : .orange
    }

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            KPITile(title: "Requests", value: summary.requests.formatted(), detail: rate)
            KPITile(title: "Tokens", value: summary.inputTokens.formatted(.number.notation(.compactName)), detail: tokensPerRequest)
            KPITile(
                title: "Success Rate",
                value: summary.successRate.map { $0.formatted(.percent.precision(.fractionLength(0...1))) } ?? "–",
                detail: summary.failures == 1 ? "1 failed" : "\(summary.failures.formatted()) failed",
                tint: successTint
            )
            KPITile(title: "Median Time", value: summary.medianMilliseconds.map(RequestTiming.format) ?? "–", detail: "p50")
        }
    }
}

private struct KPITile: View {
    let title: LocalizedStringKey
    let value: String
    let detail: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.small) {
                Text(value)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .usageSurface()
        .accessibilityElement(children: .combine)
    }
}

enum RequestTiming {
    static func format(_ milliseconds: Int) -> String {
        milliseconds < 1000
            ? "\(milliseconds) ms"
            : (Double(milliseconds) / 1000).formatted(.number.precision(.fractionLength(1))) + " s"
    }
}
