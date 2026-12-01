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
        let encoded = await Self.encodeRequestJSON(for: mode, draft: draft)
        guard !Task.isCancelled else { return }
        requestBody = encoded
    }

    @concurrent
    private nonisolated static func encodeRequestJSON(for mode: VerificationMode, draft: VerificationDraft) async -> String? {
        DashboardModel.encodedRequestJSON(for: mode, draft: draft)
    }

    private struct RequestKey: Equatable {
        let mode: VerificationMode
        let draft: VerificationDraft
    }
}
