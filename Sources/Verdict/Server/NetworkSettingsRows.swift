import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkSettingsRows: View {
    @Bindable var supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop
    @State private var copyFeedback = CopyFeedback()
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
                Button(copyFeedback.isCopied ? "Copied" : "Copy API Key", action: copyAPIKey)
            } label: {
                Text("API key")
                Text(keyError ?? "Clients send it to sign in.")
            }
        case .password:
            NetworkPasswordField(supervisor: supervisor)
        case .none:
            Label("Anyone on your network can use the model.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
        if let url = supervisor.networkBaseURL {
            AddressRow(title: "Network address", url: url)
        } else {
            LabeledContent("Network address", value: "Unavailable: this Mac's name is not a valid host name")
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
