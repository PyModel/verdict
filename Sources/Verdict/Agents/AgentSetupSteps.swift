import SwiftUI
import VerdictDomain

struct AgentSetupSteps: View {
    let agent: CodingAgent
    let snippet: String
    let needsKey: Bool

    private var registerTitle: LocalizedStringKey {
        switch agent.setup {
        case .claudeCLI, .codexCLI, .geminiCLI: "Register the MCP server"
        case .mcpServersJSON: "Add Verdict to the agent's mcpServers config"
        case .vsCodeJSON: "Add Verdict to .vscode/mcp.json"
        case .openCodeJSON: "Add Verdict to opencode.json"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            Text("Set up \(agent.name)")
                .font(.title2.bold())
            ControlCard {
                SetupStep(number: 1, title: "Install Verdict MCP", note: "One-time setup") {
                    CommandBlock(text: CodingAgent.installCommand)
                }
                Divider()
                    .padding(.horizontal, DashboardMetrics.large)
                SetupStep(number: 2, title: registerTitle, note: nil) {
                    CommandBlock(text: snippet)
                    if needsKey {
                        Text("Network sign-in is on: replace <your key> with the API key or password.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct SetupStep<Content: View>: View {
    let number: Int
    let title: LocalizedStringKey
    let note: LocalizedStringKey?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            HStack(spacing: DashboardMetrics.small) {
                Text(number, format: .number)
                    .font(.callout.bold().monospacedDigit())
                    .frame(width: 24, height: 24)
                    .background(.quaternary, in: .circle)
                Text(title)
                    .font(.headline)
                Spacer()
                if let note {
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            content
        }
        .padding(DashboardMetrics.large)
    }
}
