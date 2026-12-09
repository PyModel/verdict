import SwiftUI
import VerdictApplication

struct ServerStatusButton: View {
    let supervisor: ServerSupervisor

    @Environment(\.desktopServices) private var desktop
    @State private var showsDetails = false
    @State private var copyFeedback = CopyFeedback()

    var body: some View {
        Button(action: toggleDetails) {
            Label {
                Text(supervisor.state.shortTitle)
                    .fontWeight(.medium)
            } icon: {
                Image(systemName: supervisor.state.symbolName)
                    .symbolVariant(.circle.fill)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, supervisor.state.indicatorColor)
            }
            .labelStyle(.titleAndIcon)
            .foregroundStyle(supervisor.state.indicatorColor)
            .padding(.horizontal, DashboardMetrics.small)
            .padding(.vertical, 3)
            .background(supervisor.state.indicatorColor.opacity(0.14), in: .capsule)
        }
        .help(supervisor.state.summary)
        .accessibilityLabel(supervisor.state.shortTitle)
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
                Label(supervisor.state.summary, systemImage: supervisor.state.symbolName)
                    .symbolVariant(.circle)
                    .font(.headline)
                Text(supervisor.config.decisionsURL.absoluteString)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                Divider()
                HStack {
                    Button(
                        copyFeedback.isCopied ? "Copied" : "Copy API URL",
                        systemImage: copyFeedback.isCopied ? "checkmark" : "doc.on.doc",
                        action: copyAPIURL
                    )
                    Button("Restart Server", systemImage: "arrow.clockwise", action: supervisor.restart)
                }
            }
            .padding(DashboardMetrics.large)
            .frame(width: 340, alignment: .leading)
            .background(InitialFocusClearer())
        }
    }

    private func toggleDetails() {
        showsDetails.toggle()
    }

    private func copyAPIURL() {
        copyFeedback.copy(supervisor.config.decisionsURL.absoluteString, using: desktop)
    }
}
