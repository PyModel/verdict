import SwiftUI
import VerdictApplication
import VerdictDomain

struct NetworkAccessSection: View {
    @Bindable var supervisor: ServerSupervisor
    let copied: String?
    let copy: (_ text: String, _ id: String) -> Void

    @State private var keyError: String?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Allow Network Access")
                Text("Serve other Macs on 0.0.0.0")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Toggle("Allow Network Access", isOn: $supervisor.shareOnNetwork)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .focusable(false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)

        if supervisor.shareOnNetwork {
            Picker("Access", selection: $supervisor.networkAuth) {
                ForEach(NetworkAuth.allCases, id: \.self) { auth in
                    Text(auth.title).tag(auth)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .focusable(false)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)

            switch supervisor.networkAuth {
            case .apiKey:
                PanelRow(title: "Copy API Key", action: copyAPIKey) { CopyIcon(isCopied: copied == "key") }
                if let keyError {
                    Label(keyError, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
            case .password:
                NetworkPasswordField(supervisor: supervisor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            case .none:
                Label("Anyone on your network can use the model.", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            }

            if supervisor.networkDecisionsURL == nil {
                Label("No network URL: this Mac's name is not a valid host name.", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            } else {
                PanelRow(title: "Copy Network URL", action: copyNetworkURL) { CopyIcon(isCopied: copied == "network") }
            }
        }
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
