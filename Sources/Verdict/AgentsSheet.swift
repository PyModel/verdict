import SwiftUI
import VerdictCore

struct AgentsSheet: View {
    let supervisor: ServerSupervisor

    @Environment(\.dismiss) private var dismiss
    @State private var selection: CodingAgent.ID? = CodingAgent.all.first?.id
    @State private var copied: String?

    private var selected: CodingAgent? {
        CodingAgent.all.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connect an Agent")
                    .font(.title2.weight(.semibold))
                Text("Install verdict-mcp once, then add it to your coding agent. It reaches this Mac's server at \(supervisor.config.systemOneURL.absoluteString).")
                    .foregroundStyle(.secondary)
                snippetBox(CodingAgent.installCommand, id: "install")
            }
            .padding(20)

            Divider()

            HStack(spacing: 0) {
                List(CodingAgent.all, selection: $selection) { agent in
                    Label {
                        Text(agent.name)
                    } icon: {
                        AgentIcon(name: agent.icon)
                    }
                    .tag(agent.id)
                }
                .listStyle(.sidebar)
                .frame(width: 210)

                Divider()

                if let agent = selected {
                    VStack(alignment: .leading, spacing: 10) {
                        Label {
                            Text(agent.name).font(.headline)
                        } icon: {
                            AgentIcon(name: agent.icon)
                        }
                        Text(agent.setup.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        snippetBox(agent.snippet(baseURL: supervisor.config.systemOneURL, needsKey: supervisor.requestSecretURL != nil), id: agent.id)
                        if supervisor.requestSecretURL != nil {
                            Text("Network sign-in is on: replace <your key> with the API key or password.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Divider()

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 680, height: 520)
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = nil
        }
    }

    private func snippetBox(_ text: String, id: String) -> some View {
        HStack(alignment: .top) {
            Text(text)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                ServerActions.copy(text)
                copied = id
            } label: {
                CopyIcon(isCopied: copied == id)
            }
            .buttonStyle(.borderless)
            .help("Copy")
        }
        .padding(10)
        .background(.background.secondary, in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
    }
}
