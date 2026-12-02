import SwiftUI

struct SettingsSection<Content: View, Footer: View>: View {
    let title: LocalizedStringKey?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(_ title: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.title = title
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.headerGap) {
            if let title {
                Text(title)
                    .font(.headline)
                    .padding(.horizontal, SettingsMetrics.rowInset)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .labeledContentStyle(SettingsRowStyle())
            .padding(.horizontal, SettingsMetrics.rowInset)
            .padding(.bottom, -SettingsMetrics.dividerThickness)
            .background(SettingsMetrics.groupFill, in: SettingsMetrics.groupShape)
            .clipShape(SettingsMetrics.groupShape)
            footer
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, SettingsMetrics.rowInset)
        }
    }
}
