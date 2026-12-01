import SwiftUI

struct ControlCard<Content: View>: View {
    let title: LocalizedStringKey?
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            if let title {
                Text(title)
                    .font(.headline)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .background(.background.secondary, in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                    .strokeBorder(.separator.opacity(0.6))
            }
        }
    }
}
