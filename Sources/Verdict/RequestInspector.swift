import SwiftUI
import VerdictCore

struct RequestInspector: View {
    let mode: VerificationMode
    let draft: VerificationDraft
    let endpoint: URL
    let run: RunState

    @State private var requestBody: String?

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
        .task(id: RequestKey(mode: mode, draft: draft)) {
            await encodeRequest()
        }
    }

    private func encodeRequest() async {
        if requestBody != nil {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        }
        let (mode, draft) = (mode, draft)
        let encoded = await Task.detached { Self.encode(mode.request(from: draft)) }.value
        guard !Task.isCancelled else { return }
        requestBody = encoded
    }

    private nonisolated static func encode(_ request: DecisionRequest?) -> String? {
        guard let request else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(request) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private struct RequestKey: Equatable {
        let mode: VerificationMode
        let draft: VerificationDraft
    }
}
