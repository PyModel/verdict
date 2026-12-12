import SwiftUI
import VerdictApplication
import VerdictDomain

struct DashboardView: View {
    static let windowID = "dashboard"

    let supervisor: ServerSupervisor
    let downloader: ModelDownloader
    let model: DashboardModel
    let usage: UsageModel
    let serverLog: ServerLogModel
    let modelPicker: ModelOnboardingModel

    var body: some View {
        NavigationSplitView {
            DashboardSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 230)
        } detail: {
            VStack(spacing: 0) {
                switch model.destination {
                case .decision(let mode):
                    DecisionWorkspace(supervisor: supervisor, model: model)
                        .id(mode)
                case .server:
                    ServerPage(supervisor: supervisor)
                case .model:
                    ModelPage(supervisor: supervisor, downloader: downloader, picker: modelPicker)
                case .connection:
                    ConnectionPage(supervisor: supervisor)
                case .serverLog:
                    ServerLogPage(model: serverLog)
                case .usage:
                    UsagePage(model: usage, supervisor: supervisor, picker: modelPicker) { model.destination = .agents }
                case .agents:
                    AgentsPage(supervisor: supervisor, gateway: model.gateway)
                }
                StatusBar(supervisor: supervisor, lastRun: model.run(for: model.mode))
            }
        }
        .navigationTitle("Verdict")
        .toolbar {
            if model.destination == .usage {
                ToolbarItem(placement: .primaryAction) {
                    UsageHistoryMenu(model: usage)
                }
                .standalone()
            }
            if model.destination != .server {
                ToolbarItem(placement: .primaryAction) {
                    ServerStatusButton(supervisor: supervisor)
                }
                .standalone()
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Verdict Settings (⌘,)")
            }
            .standalone()
        }
        .frame(minWidth: 800, minHeight: 620)
        .background(InitialFocusClearer())
    }
}
