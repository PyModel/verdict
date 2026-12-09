import SwiftUI

struct UsageEmptyState: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var hint: LocalizedStringKey?

    var body: some View {
        VStack(spacing: DashboardMetrics.small) {
            UsageEmptyArt()
                .padding(.bottom, DashboardMetrics.medium)
            Text(title)
                .font(.title3.weight(.bold))
            Text(message)
                .foregroundStyle(.secondary)
            if let hint {
                Text(hint)
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, DashboardMetrics.inset * 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct UsageEmptyArt: View {
    private static let chartGradient = LinearGradient(
        colors: [.indigo, .blue, .teal, .green],
        startPoint: .bottomLeading,
        endPoint: .topTrailing
    )

    var body: some View {
        ZStack {
            tile(symbol: "chevron.left.forwardslash.chevron.right", size: 22)
                .foregroundStyle(.blue.opacity(0.7))
                .offset(x: -34, y: -24)
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 64, weight: .regular))
                .foregroundStyle(Self.chartGradient)
                .shadow(color: .blue.opacity(0.2), radius: 10, y: 6)
            tile(symbol: "point.3.connected.trianglepath.dotted", size: 22)
                .foregroundStyle(.indigo.opacity(0.8))
                .offset(x: 40, y: 28)
        }
        .frame(width: 150, height: 110)
        .accessibilityHidden(true)
    }

    private func tile(symbol: String, size: Double) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .medium))
            .frame(width: 48, height: 44)
            .background(.background, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                    .strokeBorder(.separator, lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
    }
}
