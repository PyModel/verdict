import SwiftUI
import VerdictApplication
import VerdictDomain

struct AgentsPage: View {
    let supervisor: ServerSupervisor
    let gateway: any DecisionsGateway

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
                PageHeader(title: "Agent integrations", subtitle: "Connect your coding tools to the local Verdict server.")
                AgentConnectionInstructions(supervisor: supervisor)
                AgentConnectionCheck(supervisor: supervisor, gateway: gateway)
                LocalEndpointRow(url: supervisor.config.systemOneURL, isNetwork: supervisor.config.shareOnNetwork)
            }
            .padding(DashboardMetrics.inset)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Connect an Agent")
    }
}

struct AgentConnectionInstructions: View {
    let supervisor: ServerSupervisor

    @State private var selection: CodingAgent.ID = CodingAgent.featuredIDs[0]
    @State private var showsLibrary = false

    private var selected: CodingAgent {
        CodingAgent.find(id: selection)
    }

    private var needsKey: Bool { supervisor.requiresNetworkSecret }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.large) {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                HStack {
                    Text("Choose an agent")
                        .font(.headline)
                    Spacer()
                    PopoverTrigger(title: "All Agents", systemImage: "square.grid.2x2", isPresented: $showsLibrary)
                        .help("Browse all supported agents")
                        .accessibilityValue(selected.name)
                        .popover(isPresented: $showsLibrary, arrowEdge: .bottom) {
                            AgentLibrary(selection: $selection)
                        }
                }
                HStack(spacing: DashboardMetrics.small) {
                    ForEach(CodingAgent.featured) { agent in
                        AgentTile(title: agent.name, isSelected: agent.id == selection, showsChevron: false, action: { selection = agent.id }) {
                            AgentIcon(name: agent.icon)
                        }
                    }
                }
            }
            AgentSetupSteps(agent: selected, snippet: selected.snippet(baseURL: supervisor.config.systemOneURL, needsKey: needsKey), needsKey: needsKey)
        }
    }
}
