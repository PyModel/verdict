import SwiftUI
import VerdictDomain

struct DraftFieldEditor: View {
    let field: DraftField
    @Binding var text: String

    @State private var stats = TextStats.empty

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
                    Text(stats.summary)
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
                    .task(id: text) {
                        await countText()
                    }
            } else {
                TextField(field.title, text: $text, prompt: Text(field.prompt), axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...4)
                    .inputBox()
            }
        }
    }

    private func countText() async {
        let text = text
        if stats != .empty || !text.isEmpty {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        }
        let counted = await Task.detached { TextStats(counting: text) }.value
        guard !Task.isCancelled else { return }
        stats = counted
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
