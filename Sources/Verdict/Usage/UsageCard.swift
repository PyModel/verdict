import AppKit
import SwiftUI

struct UsageCard<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    var detail: String?
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.small) {
                Text(title)
                    .font(.headline)
                if let detail {
                    Text(detail)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: DashboardMetrics.small)
                accessory
            }
            content
        }
        .padding(DashboardMetrics.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .usageSurface()
    }
}

extension UsageCard where Accessory == EmptyView {
    init(title: LocalizedStringKey, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, accessory: { EmptyView() }, content: content)
    }
}

extension View {
    func usageSurface() -> some View {
        background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
            }
    }
}

struct AgentLabel: View {
    let name: String
    let icon: String?

    var body: some View {
        HStack(spacing: DashboardMetrics.small) {
            if let icon {
                AgentIcon(name: icon)
            } else {
                Image(systemName: "terminal")
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
            }
            Text(name)
                .lineLimit(1)
        }
    }
}
