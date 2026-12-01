import SwiftUI

struct UsageCard<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                accessory
            }
            content
        }
        .padding(DashboardMetrics.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
    }
}

extension UsageCard where Accessory == EmptyView {
    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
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
