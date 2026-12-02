import SwiftUI

struct DiagnosticRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let actionTitle: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        LabeledContent {
            Button(actionTitle, action: action)
                .controlSize(.small)
                .accessibilityLabel(Text("\(Text(actionTitle)) \(Text(title))"))
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
        }
    }
}
