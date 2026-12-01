import SwiftUI
import VerdictCore

struct OnboardingConnectStep: View {
    let supervisor: ServerSupervisor
    let back: () -> Void
    let openDashboard: () -> Void
    let done: () -> Void

    @State private var selection: CodingAgent.ID = AgentsPage.featuredIDs[0]

    private var featured: [CodingAgent] {
        AgentsPage.featuredIDs.compactMap { id in CodingAgent.all.first { $0.id == id } }
    }

    private var selected: CodingAgent {
        CodingAgent.all.first { $0.id == selection } ?? CodingAgent.all[0]
    }

    private var needsKey: Bool { supervisor.requestSecretURL != nil }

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
                ForEach(featured) { agent in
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
