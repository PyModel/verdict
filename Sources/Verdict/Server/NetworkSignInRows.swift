import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkSignInRows: View {
    @Bindable var supervisor: ServerSupervisor
    let copied: String?
    let copy: (_ text: String, _ id: String) -> Void

    @State private var keyError: String?

    var body: some View {
        ControlRow("Sign-in", detail: supervisor.networkAuth == .none ? "Anyone on your network can use the model" : "Clients send it as the API key") {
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
            Divider()
            ControlRow("API key", detail: keyError ?? "Clients send it to sign in") {
                Button(copied == "key" ? "Copied" : "Copy API Key", systemImage: copied == "key" ? "checkmark" : "key", action: copyAPIKey)
            }
        case .password:
            Divider()
            NetworkPasswordField(supervisor: supervisor)
                .padding(.horizontal, DashboardMetrics.large)
                .padding(.vertical, DashboardMetrics.medium)
        case .none:
            EmptyView()
        }
        Divider()
        ControlRow("Network address", detail: networkURL) {
            Button(copied == "network" ? "Copied" : "Copy", systemImage: copied == "network" ? "checkmark" : "doc.on.doc", action: copyNetworkURL)
                .disabled(supervisor.networkDecisionsURL == nil)
        }
    }

    private var networkURL: String {
        supervisor.networkDecisionsURL?.absoluteString ?? "Unavailable: this Mac's name is not a valid host name"
    }

    private func copyAPIKey() {
        do {
            copy(try supervisor.readAPIKey().rawValue, "key")
            keyError = nil
        } catch {
            keyError = error.localizedDescription
        }
    }

    private func copyNetworkURL() {
        guard let url = supervisor.networkDecisionsURL else { return }
        copy(url.absoluteString, "network")
    }
}
