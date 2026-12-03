import SwiftUI

struct CodeSection: View {
    let title: LocalizedStringKey
    let code: String?
    let placeholder: LocalizedStringKey

    @Environment(\.desktopServices) private var desktop

    var body: some View {
        Section {
            if let code {
                let preview = code.prefix(12_000)
                Text(verbatim: String(preview))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if preview.endIndex != code.endIndex {
                    Text("Preview shortened. Copy for the full text.").font(.caption).foregroundStyle(.secondary)
                }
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
