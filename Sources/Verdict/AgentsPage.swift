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
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Connect an Agent")
    }

    private func select(_ agent: CodingAgent) {
        selection = agent.id
    }

    private func showLibrary() {
        showsLibrary = true
    }
}
