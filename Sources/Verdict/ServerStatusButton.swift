import SwiftUI
import VerdictCore

struct ServerStatusButton: View {
    let supervisor: ServerSupervisor

    @State private var showsDetails = false
    @State private var copied = false

    var body: some View {
        Button(action: toggleDetails) {
            Label {
                Text(verbatim: "\(supervisor.state.shortTitle)  :\(supervisor.port)")
                    .monospacedDigit()
            } icon: {
                Image(systemName: supervisor.state.symbolName)
                    .foregroundStyle(supervisor.state.indicatorColor)
            }
            .labelStyle(.titleAndIcon)
        }
        .help(supervisor.state.summary)
        .accessibilityLabel("\(supervisor.state.shortTitle), port \(supervisor.port)")
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                Label(supervisor.state.summary, systemImage: supervisor.state.symbolName)
                    .font(.headline)
                Text(supervisor.config.decisionsURL.absoluteString)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                Divider()
                HStack {
                    Button(copied ? "Copied" : "Copy API URL", systemImage: copied ? "checkmark" : "doc.on.doc", action: copyAPIURL)
                    Button("Restart Server", systemImage: "arrow.clockwise", action: supervisor.restart)
                }
            }
            .padding(DashboardMetrics.large)
            .frame(width: 340, alignment: .leading)
        }
        .task(id: copied) {
            await resetCopied()
        }
    }

    private func toggleDetails() {
        showsDetails.toggle()
    }

    private func copyAPIURL() {
        ServerActions.copy(supervisor.config.decisionsURL.absoluteString)
        copied = true
    }

    private func resetCopied() async {
        guard copied else { return }
        try? await Task.sleep(for: .seconds(1.5))
        copied = false
    }
}
