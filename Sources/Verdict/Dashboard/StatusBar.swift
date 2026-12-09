import SwiftUI
import VerdictApplication
import VerdictDomain

struct StatusBar: View {
    let supervisor: ServerSupervisor
    let lastRun: RunState

    @State private var serverMemory: UInt64?

    private var requestTime: Duration? {
        if case .finished(let completed) = lastRun { completed.response.requestTime } else { nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: DashboardMetrics.large) {
                Label {
                    Text(supervisor.config.shareOnNetwork ? "Network 0.0.0.0" : "Local only")
                } icon: {
                    if supervisor.config.shareOnNetwork {
                        Image(systemName: "network")
                    } else {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.green)
                    }
                }
                .help(supervisor.config.shareOnNetwork ? "The server listens on every interface" : "The server listens on 127.0.0.1 only")
                Spacer()
                if let requestTime {
                    Label(RuntimeFormat.milliseconds(requestTime), systemImage: "timer")
                        .help("Round trip of the last request, measured by Verdict, including HTTP")
                }
                if supervisor.isAsleep {
                    Label("Server asleep", systemImage: "moon.zzz")
                        .help("The model is unloaded to free memory. The next request loads it again.")
                } else if let serverMemory {
                    Label("Server \(serverMemory.formatted(.byteCount(style: .memory)))", systemImage: "memorychip")
                        .help("Physical footprint of the llama-server process")
                }
            }
            .font(.caption)
            .labelStyle(StatusBarLabelStyle())
            .foregroundStyle(.secondary)
            .padding(.horizontal, DashboardMetrics.large)
            .frame(height: 26)
        }
        .background(.bar)
        .task(id: StatusKey(requestTime: requestTime, state: supervisor.state, asleep: supervisor.isAsleep)) {
            refreshServerMemory()
        }
    }

    private func refreshServerMemory() {
        serverMemory = supervisor.serverMemoryBytes
    }
}

private struct StatusKey: Equatable {
    let requestTime: Duration?
    let state: ServerState
    let asleep: Bool
}

private struct StatusBarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DashboardMetrics.tight) {
            configuration.icon
                .imageScale(.small)
            configuration.title
                .monospacedDigit()
        }
    }
}
