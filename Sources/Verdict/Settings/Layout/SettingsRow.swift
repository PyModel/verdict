import SwiftUI

struct SettingsRow<Label: View, Trailing: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                label
                    .layoutPriority(1)
                Spacer(minLength: SettingsMetrics.rowGap)
                trailing
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, SettingsMetrics.rowPadding)
            .frame(minHeight: SettingsMetrics.rowMinHeight)
            Divider()
        }
    }
}

extension SettingsRow where Label == SettingsRowTitle {
    init(_ title: LocalizedStringKey, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.label = SettingsRowTitle(title: title, detail: detail)
        self.trailing = trailing()
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(@ViewBuilder label: () -> Label) {
        self.label = label()
        self.trailing = EmptyView()
    }
}
