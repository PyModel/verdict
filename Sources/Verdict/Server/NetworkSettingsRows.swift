import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkSettingsRows: View {
    @Bindable var supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop
    @State private var copied = false
    @State private var keyError: String?

    var body: some View {
        Picker("Sign-in", selection: $supervisor.networkAuth) {
            ForEach(NetworkAuth.allCases, id: \.self) { auth in
                Text(auth.title).tag(auth)
            }
        }
        switch supervisor.networkAuth {
        case .apiKey:
            LabeledContent {
                Button(copied ? "Copied" : "Copy API Key", action: copyAPIKey)
            } label: {
                Text("API key")
                Text(keyError ?? "Clients send it to sign in.")
            }
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        case .password:
            NetworkPasswordField(supervisor: supervisor)
        case .none:
            Label("Anyone on your network can use the model.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        AddressRow(title: "Network address", url: supervisor.networkBaseURL)
    }

    private func copyAPIKey() {
        do {
            desktop.copyToClipboard(try supervisor.readAPIKey())
            copied = true
            keyError = nil
        } catch {
            keyError = error.localizedDescription
        }
    }
}
