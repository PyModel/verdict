import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkSettingsRows: View {
    @Bindable var supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()
    @State private var keyError: String?

    var body: some View {
        SettingsRow("Sign-in") {
            Picker("Sign-in", selection: $supervisor.networkAuth) {
                ForEach(NetworkAuth.allCases, id: \.self) { auth in
                    Text(auth.title).tag(auth)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        switch supervisor.networkAuth {
        case .apiKey:
            SettingsRow("API key", detail: keyError ?? "Clients send it to sign in.") {
                Button(copyFeedback.isCopied ? "Copied" : "Copy API Key", action: copyAPIKey)
            }
        case .password:
            SettingsRow {
                NetworkPasswordField(supervisor: supervisor)
            }
        case .none:
            SettingsRow {
                Label("Anyone on your network can use the model.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
        if let url = supervisor.networkBaseURL {
            AddressRow(title: "Network address", url: url)
        } else {
            LabeledContent("Network address") {
                Text("Unavailable: this Mac's name is not a valid host name")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func copyAPIKey() {
        do {
            copyFeedback.copy(try supervisor.readAPIKey().rawValue, using: desktop)
            keyError = nil
        } catch {
            keyError = error.localizedDescription
        }
    }
}
