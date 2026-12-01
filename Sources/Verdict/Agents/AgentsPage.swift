import SwiftUI
import VerdictApplication
import VerdictDomain

struct AgentsPage: View {
    let supervisor: ServerSupervisor

    @State private var selection: CodingAgent.ID = CodingAgent.featuredIDs[0]
    @State private var showsLibrary = false

    private var selected: CodingAgent {
        CodingAgent.find(id: selection)
    }

    private var otherSelected: CodingAgent? {
        CodingAgent.featuredIDs.contains(selection) ? nil : selected
    }

    private var needsKey: Bool { supervisor.requiresNetworkSecret }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Agent integrations", subtitle: "Connect your coding tools to the local Verdict server.")
                VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                    Text("Choose an agent")
                        .font(.headline)
                    HStack(spacing: DashboardMetrics.small) {
                        ForEach(CodingAgent.featured) { agent in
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
                                    .accessibilityHidden(true)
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
