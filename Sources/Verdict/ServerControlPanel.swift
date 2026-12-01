import SwiftUI
import VerdictCore

struct ServerControlPanel: View {
    let supervisor: ServerSupervisor
    let showOnboarding: () -> Void
    let showAgents: () -> Void

    @State private var copied = false

    var body: some View {
        List {
            Section {
                ServerSummary(state: supervisor.state, endpoint: supervisor.config.decisionsURL, port: supervisor.port)
            }

            Section {
                SidebarAction("Restart Server", systemImage: "arrow.clockwise", action: supervisor.restart)
                    .help("Stop and start llama-server with the current settings")
                SidebarAction(copied ? "Copied" : "Copy API URL", systemImage: copied ? "checkmark" : "doc.on.doc", action: copyAPIURL)
                    .help(supervisor.config.decisionsURL.absoluteString)
                SidebarAction(title: supervisor.needsModel ? "Download Model…" : "Model", systemImage: "cpu", action: showOnboarding) {
                    if let variant = supervisor.config.modelVariant {
                        Text(variant)
                            .font(.caption.monospaced())
                    }
                }
            }

            Section {
                SidebarAction("Configuration", systemImage: "doc.badge.gearshape", action: ServerActions.openConfigFile)
                SidebarAction("Model Files", systemImage: "folder") { ServerActions.showModelFiles(of: supervisor) }
                SidebarAction("Server Log", systemImage: "doc.text", action: ServerActions.openServerLog)
            }

            Section {
                SidebarAction("Connect an Agent…", systemImage: "point.3.connected.trianglepath.dotted", action: showAgents)
                    .help("Set up verdict-mcp in Claude Code, Codex, Cursor and other agents")
            }
        }
        .listStyle(.sidebar)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func copyAPIURL() {
        ServerActions.copy(supervisor.config.decisionsURL.absoluteString)
        copied = true
    }
}
