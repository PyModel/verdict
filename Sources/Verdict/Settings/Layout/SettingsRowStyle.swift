import SwiftUI

struct SettingsRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        SettingsRow {
            configuration.label
        } trailing: {
            configuration.content
                .foregroundStyle(.secondary)
        }
    }
}
