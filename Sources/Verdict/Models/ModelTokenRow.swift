import SwiftUI
import VerdictApplication

struct ModelTokenRow: View {
    let model: ModelOnboardingModel
    @State private var addingToken = false

    var body: some View {
        ControlRow("Hugging Face token", detail: model.tokenError ?? (model.hasSavedToken ? "Saved in Keychain" : "Optional · Higher download limits")) {
            if model.hasSavedToken {
                Button("Remove", role: .destructive, action: model.removeToken)
            } else {
                Button("Add token…") { addingToken = true }
                    .popover(isPresented: $addingToken) {
                        TokenEditor(model: model) { addingToken = false }
                    }
            }
        }
        .onAppear(perform: model.refreshTokenStatus)
    }
}

private struct TokenEditor: View {
    let model: ModelOnboardingModel
    let close: () -> Void

    @State private var draft = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            Text("Add Hugging Face token").font(.headline)
            SecureField("Access token", text: $draft, prompt: Text(verbatim: "hf_…"))
            Text("Use a read token. Verdict saves it in your login keychain.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.isEmpty)
            }
        }
        .padding(DashboardMetrics.large)
        .frame(width: 320)
    }

    private func save() {
        do {
            try model.saveToken(draft)
            close()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
