import SwiftUI
import VerdictDomain

struct AgentLibrary: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selection: CodingAgent.ID

    @State private var search = ""

    private var agents: [CodingAgent] {
        guard !search.isEmpty else { return CodingAgent.all }
        return CodingAgent.all.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search agents", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(DashboardMetrics.medium)
            Divider()
            List(agents) { agent in
                Button {
                    choose(agent)
                } label: {
                    Label {
                        Text(agent.name)
                    } icon: {
                        AgentIcon(name: agent.icon)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(agent.id == selection ? Color.accentColor.opacity(0.16) : Color.clear)
            }
            .listStyle(.plain)
            .overlay {
                if agents.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .frame(width: 280, height: 360)
    }

    private func choose(_ agent: CodingAgent) {
        selection = agent.id
        dismiss()
    }
}
