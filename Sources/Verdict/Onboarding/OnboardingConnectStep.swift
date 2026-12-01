import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingConnectStep: View {
    let supervisor: ServerSupervisor
    let back: () -> Void
    let openDashboard: () -> Void
    let done: () -> Void

    @State private var selection: CodingAgent.ID = CodingAgent.featuredIDs[0]

    private var selected: CodingAgent {
        CodingAgent.find(id: selection)
    }

    private var needsKey: Bool { supervisor.requiresNetworkSecret }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                Text("Connect your agent")
                    .font(.title.bold())
                Text("Pick your coding agent and run the two commands. You can set up more agents later from Overview.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: DashboardMetrics.small) {
                ForEach(CodingAgent.featured) { agent in
                    AgentTile(title: agent.name, isSelected: agent.id == selection, showsChevron: false, action: { selection = agent.id }) {
                        AgentIcon(name: agent.icon)
                    }
                }
            }
            .padding(.top, DashboardMetrics.large)

            ScrollView {
                AgentSetupSteps(agent: selected, snippet: selected.snippet(baseURL: supervisor.config.systemOneURL, needsKey: needsKey), needsKey: needsKey)
                    .padding(.top, DashboardMetrics.large)
            }
            .scrollBounceBehavior(.basedOnSize)

            Label("Verdict lives in the menu bar. Click its icon for status, the server address and settings.", systemImage: "menubar.arrow.up.rectangle")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.vertical, DashboardMetrics.medium)

            HStack {
                Button("Back", action: back)
                Spacer()
                Button("Open Overview", action: openDashboard)
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
    }
}
