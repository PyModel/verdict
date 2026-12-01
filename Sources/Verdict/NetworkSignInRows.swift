import SwiftUI
import VerdictCore

struct NetworkSignInRows: View {
    @Bindable var supervisor: ServerSupervisor
    let copied: String?
    let copy: (_ text: String, _ id: String) -> Void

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
            ControlRow("API key") {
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
        }
    }

    private var networkURL: String {
        supervisor.config.networkDecisionsURL(hostName: ProcessInfo.processInfo.hostName).absoluteString
    }

    private func copyAPIKey() {
        guard let key = try? ServerAPIKey.read(at: supervisor.apiKeyURL) else { return }
        copy(key, "key")
    }

    private func copyNetworkURL() {
        copy(networkURL, "network")
    }
}
