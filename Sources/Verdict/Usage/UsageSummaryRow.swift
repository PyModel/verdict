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
            KPITile(title: "Requests", symbol: "waveform.path.ecg", accent: .teal, value: summary.requests.formatted(), detail: rate)
            KPITile(
                title: "Tokens",
                symbol: "chevron.left.forwardslash.chevron.right",
                accent: .indigo,
                value: summary.inputTokens.formatted(.number.notation(.compactName)),
                detail: tokensPerRequest
            )
            KPITile(
                title: "Success Rate",
                symbol: "checkmark.seal",
                accent: .green,
                value: summary.successRate.map { $0.formatted(.percent.precision(.fractionLength(0...1))) } ?? "–",
                detail: summary.failures == 1 ? "1 failed" : "\(summary.failures.formatted()) failed",
                tint: successTint,
                meter: summary.successRate
            )
            KPITile(title: "Median Time", symbol: "timer", accent: .secondary, value: summary.medianMilliseconds.map(RequestTiming.format) ?? "–", detail: "p50")
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct KPITile: View {
    let title: LocalizedStringKey
    let symbol: String
    let accent: Color
    let value: String
    let detail: String
    var tint: Color = .primary
    var meter: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            HStack(spacing: DashboardMetrics.small) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Image(systemName: symbol)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.small) {
                Text(value)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .monospacedDigit()
            if let meter {
                Capsule()
                    .fill(.quaternary)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(tint)
                            .scaleEffect(x: min(max(meter, 0), 1), anchor: .leading)
                    }
                    .frame(height: 4)
                    .padding(.top, DashboardMetrics.small)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .usageSurface()
        .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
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
