import SwiftUI
import VerdictApplication
import VerdictDomain

struct DashboardCommands: Commands {
    let supervisor: ServerSupervisor
    let model: DashboardModel
    let reporter: IssueReporter
    let desktop: any DesktopServices

    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Decisions") {
            ForEach(Array(VerificationMode.allCases.enumerated()), id: \.element) { index, mode in
                Button(mode.title) { model.mode = mode }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Divider()
            Button("Quick Decision") { openWindow(id: QuickDecision.windowID) }
            Button("Copy API URL") { desktop.copyToClipboard(supervisor.config.decisionsURL.absoluteString) }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Button("Restart Server", action: supervisor.restart)
        }
        CommandGroup(replacing: .help) {
            Button("Report an Issue…", action: reportIssue)
        }
    }

    private func reportIssue() {
        openWindow.reportBug(with: reporter)
    }
}
