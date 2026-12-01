import SwiftUI
import VerdictDomain

struct UsageSummaryRow: View {
    let summary: UsageSummary

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            SummaryTile(title: "Requests", value: summary.requests.formatted(), systemImage: "arrow.left.arrow.right")
            SummaryTile(
                title: "Success Rate",
                value: summary.successRate.map { $0.formatted(.percent.precision(.fractionLength(0...1))) } ?? "–",
                systemImage: "checkmark.circle"
            )
            SummaryTile(title: "Median Time", value: summary.medianMilliseconds.map(RequestTiming.format) ?? "–", systemImage: "timer")
            SummaryTile(title: "Tokens", value: summary.inputTokens.formatted(.number.notation(.compactName)), systemImage: "text.word.spacing")
        }
    }
}

private struct SummaryTile: View {
    let title: LocalizedStringKey
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            Label(title, systemImage: systemImage)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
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
