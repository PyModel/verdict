import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkPasswordField: View {
    let supervisor: ServerSupervisor

    @State private var password = ""
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SecureField("Password", text: $password, prompt: Text(supervisor.hasNetworkPassword ? "New password" : "Set a password"))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(save)
                Button("Save", action: save)
                    .disabled(password.isEmpty)
            }
            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func save() {
        do {
            try supervisor.setNetworkPassword(NetworkPassword(password))
            password = ""
            message = "Saved. Clients send it as the API key."
        } catch {
            message = error.localizedDescription
        }
    }
}
