import SwiftUI
import VerdictCore

struct RequestInspector: View {
    let mode: VerificationMode
    let draft: VerificationDraft
    let endpoint: URL
    let run: RunState

    private var requestBody: String? {
        guard let request = mode.request(from: draft) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(request) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private var rawResponse: String? {
        if case .finished(let completed) = run { completed.response.rawJSON } else { nil }
    }

    var body: some View {
        Form {
            Section("Endpoint") {
                LabeledContent("Method", value: "POST")
                LabeledContent("URL") {
                    Text(endpoint.absoluteString)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
                LabeledContent("MCP tool") {
                    Text(mode.toolName)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
            }
            CodeSection(title: "Request Body", code: requestBody, placeholder: "Fill in every required field to see the body Verdict sends.")
            CodeSection(title: "Raw Response", code: rawResponse, placeholder: "Run a request to see the server's reply.")
        }
        .formStyle(.grouped)
    }
}

private struct CodeSection: View {
    let title: LocalizedStringKey
    let code: String?
    let placeholder: LocalizedStringKey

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
        ServerActions.copy(code)
    }
}
