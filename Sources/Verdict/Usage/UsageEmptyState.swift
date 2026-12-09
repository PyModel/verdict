import AppKit
import SwiftUI

struct UsageEmptyState: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var hint: LocalizedStringKey?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFloating = false

    var body: some View {
        VStack(spacing: 6) {
            UsageEmptyArt()
                .offset(y: isFloating ? -4 : 2)
                .padding(.bottom, DashboardMetrics.small)
            Text(title)
                .font(.system(size: 18, weight: .bold))
            Text(message)
                .font(.system(size: 13.5))
                .foregroundStyle(.secondary)
            if let hint {
                Text(hint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, DashboardMetrics.inset * 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) {
                isFloating = true
            }
        }
    }
}

@MainActor
enum UsageIllustration {
    static let image: NSImage? = Bundle.main
        .url(forResource: "agent-analytics-3d-transparent", withExtension: "svg", subdirectory: "Illustrations")
        .flatMap(NSImage.init(contentsOf:))
}

private struct UsageEmptyArt: View {
    private static let chartGradient = LinearGradient(
        colors: [.indigo, .blue, .teal, .green],
        startPoint: .bottomLeading,
        endPoint: .topTrailing
    )

    var body: some View {
        if let image = UsageIllustration.image {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 280, height: 200)
                .accessibilityHidden(true)
        } else {
            symbolArt
        }
    }

    private var symbolArt: some View {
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
