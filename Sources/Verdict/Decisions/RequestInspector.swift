import SwiftUI
import VerdictApplication
import VerdictDomain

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
            CodeSection(title: "Raw Response", code: rawResponse, placeholder: "Run a request to see the server's reply.")
            Section("Endpoint") {
                LabeledContent("Method", value: "POST")
                LabeledContent("URL") {
                    Text(endpoint.absoluteString)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
                if let tool = mode.toolName {
                    LabeledContent("MCP tool") {
                        Text(tool)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                    }
                }
            }
            CodeSection(title: draft.images.isEmpty ? "Current Request Body" : "Current Request Body (image bytes omitted)",
                        code: requestBody, placeholder: "Complete the input and questions to preview the request.")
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
        let encoded: String?
        do {
            encoded = try await Self.encodeRequestJSON(for: mode, draft: draft)
        } catch {
            encoded = "Could not encode the request: \(error.localizedDescription)"
        }
        guard !Task.isCancelled else { return }
        requestBody = encoded
    }

    @concurrent
    private nonisolated static func encodeRequestJSON(for mode: VerificationMode, draft: VerificationDraft) async throws -> String? {
        guard let request = mode.request(from: draft) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let preview = DecisionRequest(state: request.state, questions: request.questions)
        return String(decoding: try encoder.encode(preview), as: UTF8.self)
    }

    private struct RequestKey: Equatable {
        let mode: VerificationMode
        let draft: VerificationDraft
    }
}
