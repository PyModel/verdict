import SwiftUI
import VerdictDomain

struct AgentLibrary: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var selection: CodingAgent.ID

    @State private var search = ""

    private var agents: [CodingAgent] {
        guard !search.isEmpty else { return CodingAgent.all }
        return CodingAgent.all.filter { $0.name.localizedStandardContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DashboardMetrics.small) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search agents", text: $search)
                    .textFieldStyle(.plain)
            }
            .padding(DashboardMetrics.medium)
            Divider()
            List(agents) { agent in
                Button {
                    choose(agent)
                } label: {
                    HStack(spacing: DashboardMetrics.small) {
                        AgentIcon(name: agent.icon)
                        Text(agent.name)
                        Spacer()
                        if agent.id == selection {
                            Image(systemName: "checkmark")
                                .font(.caption.bold())
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 30)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(agent.id == selection ? .isSelected : [])
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .overlay {
                if agents.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .frame(width: 280, height: 360)
        .background(InitialFocusClearer())
    }

    private func choose(_ agent: CodingAgent) {
        selection = agent.id
        dismiss()
    }
}
