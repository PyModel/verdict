import SwiftUI

struct CodeSection: View {
    let title: LocalizedStringKey
    let code: String?
    let placeholder: LocalizedStringKey

    @Environment(\.desktopServices) private var desktop

    var body: some View {
        Section {
            if let code {
                Text(code)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(placeholder)
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text(title)
                Spacer()
                if code != nil {
                    Button("Copy", action: copy)
                        .buttonStyle(.link)
                }
            }
        }
    }

    private func copy() {
        guard let code else { return }
        desktop.copyToClipboard(code)
    }
}
