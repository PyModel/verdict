import SwiftUI
import VerdictDomain

struct EditorActions: View {
    @Binding var text: String
    @Environment(\.desktopServices) private var desktop

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Button("Paste", action: paste)
                .help("Add the clipboard's text to the end")
            Button("Copy", action: copy)
                .disabled(text.isEmpty)
            Button("Clear", action: clear)
                .disabled(text.isEmpty)
        }
        .buttonStyle(.link)
        .font(.caption)
    }

    private func paste() {
        guard let pasted = desktop.readClipboard(), !pasted.isEmpty else { return }
        text = VerificationDraft.appending(pasted, to: text)
    }

    private func copy() {
        desktop.copyToClipboard(text)
    }

    private func clear() {
        text = ""
    }
}
