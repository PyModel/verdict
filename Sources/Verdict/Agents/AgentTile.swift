import SwiftUI

struct AgentTile<Icon: View>: View {
    let title: String
    let isSelected: Bool
    let showsChevron: Bool
    let action: () -> Void
    @ViewBuilder let icon: Icon

    var body: some View {
        Button(action: action) {
            VStack(spacing: DashboardMetrics.small) {
                icon
                    .frame(width: 22, height: 22)
                HStack(spacing: DashboardMetrics.tight) {
                    Text(title)
                        .lineLimit(1)
                    if showsChevron {
                        Image(systemName: "chevron.down")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(.rect)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(.background.secondary), in: .rect(cornerRadius: DashboardMetrics.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.cornerRadius)
                    .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator.opacity(0.6)), lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
