import SwiftUI

struct RuntimeMetric: View {
    let title: LocalizedStringKey
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            Text(title)
                .foregroundStyle(.secondary)
            Text(value, format: .number)
                .font(.title.bold().monospacedDigit())
                .textSelection(.enabled)
        }
        .padding(DashboardMetrics.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
