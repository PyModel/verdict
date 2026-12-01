import AppKit
import SwiftUI
import VerdictCore

struct DraftEditor: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            ForEach(mode.fields) { field in
                DraftFieldEditor(field: field, text: $draft[field])
            }
        }
    }
}

private struct DraftFieldEditor: View {
    let field: DraftField
    @Binding var text: String

    private var title: String {
        field.isRequired ? field.title : "\(field.title) (optional)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            HStack(spacing: DashboardMetrics.medium) {
                Text(title)
                    .font(.subheadline.bold())
                Spacer()
                if field.isMultiline {
                    Text(TextStats(text: text).summary)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    EditorActions(text: $text)
                }
            }
            if field.isMultiline {
                TextEditor(text: $text)
                    .font(.callout.monospaced())
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 72, maxHeight: .infinity)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(field.prompt)
                                .font(.callout)
                                .foregroundStyle(.tertiary)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .inputBox()
                    .accessibilityLabel(field.title)
            } else {
                TextField(field.title, text: $text, prompt: Text(field.prompt), axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...4)
                    .inputBox()
            }
        }
    }
}

private struct EditorActions: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Button("Paste", action: paste)
            Button("Copy", action: copy)
                .disabled(text.isEmpty)
            Button("Clear", action: clear)
                .disabled(text.isEmpty)
        }
        .buttonStyle(.link)
        .font(.caption)
    }

    private func paste() {
        guard let pasted = NSPasteboard.general.string(forType: .string) else { return }
        text = pasted
    }

    private func copy() {
        ServerActions.copy(text)
    }

    private func clear() {
        text = ""
    }
}

private struct TextStats {
    let text: String

    var summary: String {
        let lines = text.isEmpty ? 0 : text.split(separator: "\n", omittingEmptySubsequences: false).count
        return "\(lines) lines · \(text.count.formatted()) characters"
    }
}

private extension View {
    func inputBox() -> some View {
        padding(DashboardMetrics.small)
            .background(.quinary, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                    .strokeBorder(.separator)
            }
    }
}
