import SwiftUI
import VerdictCore

struct DraftEditor: View {
    let mode: VerificationMode
    @Binding var draft: VerificationDraft

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            ForEach(mode.fields) { field in
                VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                    Text(field.isRequired ? field.title : "\(field.title) (optional)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if field.isMultiline {
                        TextEditor(text: $draft[field])
                            .font(.body.monospaced())
                            .scrollContentBackground(.hidden)
                            .scrollIndicators(.hidden)
                            .frame(minHeight: 88, maxHeight: 200)
                            .overlay(alignment: .topLeading) {
                                if draft[field].isEmpty {
                                    Text(field.prompt)
                                        .foregroundStyle(.tertiary)
                                        .padding(.leading, 5)
                                        .allowsHitTesting(false)
                                }
                            }
                            .inputBox()
                            .accessibilityLabel(field.title)
                    } else {
                        TextField(field.title, text: $draft[field], prompt: Text(field.prompt), axis: .vertical)
                            .textFieldStyle(.plain)
                            .lineLimit(1...3)
                            .inputBox()
                    }
                }
            }
        }
    }
}

private extension View {
    func inputBox() -> some View {
        padding(DashboardMetrics.small)
            .background(.background, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                    .strokeBorder(.separator)
            }
    }
}
