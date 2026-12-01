import SwiftUI

struct ControlRow<Accessory: View>: View {
    let title: LocalizedStringKey
    let detail: String?
    @ViewBuilder let accessory: Accessory

    init(_ title: LocalizedStringKey, detail: String? = nil, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.detail = detail
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: DashboardMetrics.medium)
            accessory
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }
}
