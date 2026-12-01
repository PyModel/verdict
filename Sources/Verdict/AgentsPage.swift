import SwiftUI
import VerdictCore

struct AgentsPage: View {
    let supervisor: ServerSupervisor

    @State private var selection: CodingAgent.ID = "claude-code"
    @State private var showsLibrary = false

    private static let featuredIDs = ["claude-code", "codex", "cursor", "gemini"]

    private var featured: [CodingAgent] {
        Self.featuredIDs.compactMap { id in CodingAgent.all.first { $0.id == id } }
    }

    private var selected: CodingAgent {
        CodingAgent.all.first { $0.id == selection } ?? CodingAgent.all[0]
    }

    private var otherSelected: CodingAgent? {
        Self.featuredIDs.contains(selection) ? nil : selected
    }

    private var needsKey: Bool { supervisor.requestSecretURL != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Agent integrations", subtitle: "Connect your coding tools to the local Verdict server.")
                VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                    Text("Choose an agent")
                        .font(.headline)
                    HStack(spacing: DashboardMetrics.small) {
                        ForEach(featured) { agent in
                            AgentTile(title: agent.name, isSelected: agent.id == selection, showsChevron: false, action: { select(agent) }) {
                                AgentIcon(name: agent.icon)
                            }
                        }
                        AgentTile(title: otherSelected?.name ?? "All agents", isSelected: otherSelected != nil, showsChevron: true, action: showLibrary) {
                            if let otherSelected {
                                AgentIcon(name: otherSelected.icon)
                            } else {
                                Image(systemName: "ellipsis")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .popover(isPresented: $showsLibrary, arrowEdge: .bottom) {
                            AgentLibrary(selection: $selection)
                        }
                    }
                }
                AgentSetupSteps(agent: selected, snippet: selected.snippet(baseURL: supervisor.config.systemOneURL, needsKey: needsKey), needsKey: needsKey)
                LocalEndpointRow(url: supervisor.config.systemOneURL, isNetwork: supervisor.config.shareOnNetwork)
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

        }
        .navigationTitle("Connect an Agent")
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
