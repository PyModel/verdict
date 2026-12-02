import SwiftUI

struct SettingsToggleRow: View {
    let title: LocalizedStringKey
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title, detail: detail) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityHint(detail.map { Text($0) } ?? Text(verbatim: ""))
        }
    }
}
