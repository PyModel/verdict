import SwiftUI
import VerdictCore

struct DashboardCommands: Commands {
    let supervisor: ServerSupervisor
    let model: DashboardModel
    let reporter: IssueReporter

    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Decisions") {
            ForEach(Array(VerificationMode.allCases.enumerated()), id: \.element) { index, mode in
                Button(mode.title) { model.mode = mode }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Divider()
            Button("Copy API URL") { ServerActions.copy(supervisor.config.decisionsURL.absoluteString) }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button("Restart Server", action: supervisor.restart)
        }
        CommandGroup(replacing: .help) {
            Button("Report an Issue…", action: reportIssue)
        }
    }

    private func reportIssue() {
        reporter.start(kind: .bug)
        openWindow(id: IssueReporter.windowID)
    }
}
