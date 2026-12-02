import SwiftUI
import VerdictApplication
import VerdictDomain

struct CurrentModelRows: View {
    let supervisor: ServerSupervisor
    let showOnboarding: () -> Void

    private var config: ServerConfig { supervisor.config }

    private var details: String {
        [config.modelVariant, supervisor.supportsImages ? "Text and images" : "Text only"].compactMap(\.self).joined(separator: " · ")
    }

    private var status: (title: String, color: Color) {
        if supervisor.needsModel { return ("Not downloaded", .orange) }
        let title = switch supervisor.state {
        case .ready: supervisor.isAsleep ? "Unloaded while idle" : "Loaded"
        case .loading, .restarting: "Loading"
        case .failed, .stopped: "Not loaded"
        }
        return (title, supervisor.state.indicatorColor)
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
                        .font(.headline)
                        .textSelection(.enabled)
                    Text(details)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            LabeledContent("Status") {
                StatusDot(title: Self.statusTitle(status.title, memory: memoryInUse), color: status.color)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var memoryInUse: UInt64? {
        guard supervisor.state.isReady else { return nil }
        return supervisor.serverMemoryBytes
    }

    static func statusTitle(_ title: String, memory: UInt64?) -> String {
        guard let memory else { return title }
        return "\(title) · \(memory.formatted(.byteCount(style: .memory)))"
    }
}
