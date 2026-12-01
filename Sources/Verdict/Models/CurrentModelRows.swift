import SwiftUI
import VerdictApplication
import VerdictDomain

struct CurrentModelRows: View {
    let supervisor: ServerSupervisor
    let showOnboarding: () -> Void

    private var config: ServerConfig { supervisor.config }

    private var supportsImages: Bool {
        if case .ready(let images) = supervisor.state { images } else { config.mmprojPath != nil }
    }

    private var details: String {
        [config.modelVariant, supportsImages ? "Text and images" : "Text only"].compactMap(\.self).joined(separator: " · ")
    }

    private var status: (title: String, color: Color) {
        if supervisor.needsModel { return ("Not downloaded", .orange) }
        switch supervisor.state {
        case .ready: return ("Loaded", .green)
        case .loading, .restarting: return ("Loading", .orange)
        case .failed: return ("Not loaded", .red)
        case .stopped: return ("Not loaded", .gray)
        }
    }

    var body: some View {
        LabeledContent {
            Button(supervisor.needsModel ? "Download…" : "Change…", action: showOnboarding)
        } label: {
            HStack(spacing: DashboardMetrics.medium) {
                Image(systemName: "cpu")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 32, height: 32)
                    .background(.tint.opacity(0.15), in: .rect(cornerRadius: 7))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(config.modelAlias)
                        .textSelection(.enabled)
                    Text(details)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        LabeledContent("Status") {
            StatusDot(title: status.title, color: status.color)
        }
        if supervisor.state.isReady {
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                if let bytes = supervisor.serverMemoryBytes {
                    LabeledContent("Memory", value: bytes.formatted(.byteCount(style: .memory)))
                }
            }
        }
    }
}
