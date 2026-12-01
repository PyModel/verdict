import SwiftUI

struct ModelIdentityCard: View {
    let name: String
    let metadata: String
    let supportsImages: Bool
    let actionTitle: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        ControlCard {
            HStack(spacing: DashboardMetrics.large) {
                Image(systemName: "cpu")
                    .font(.title)
                    .foregroundStyle(.tint)
                    .frame(width: 56, height: 56)
                    .background(.tint.opacity(0.16), in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                    Text(name)
                        .font(.title2.bold())
                        .textSelection(.enabled)
                    Text(metadata)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: DashboardMetrics.medium)
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(DashboardMetrics.large)
            Divider()
                .padding(.horizontal, DashboardMetrics.large)
            Label(supportsImages ? "Text and image input supported" : "Text input only", systemImage: supportsImages ? "photo" : "text.alignleft")
                .foregroundStyle(.secondary)
                .padding(.horizontal, DashboardMetrics.large)
                .padding(.vertical, DashboardMetrics.medium)
        }
    }
}
