import SwiftUI
import VerdictCore

struct DashboardCommands: Commands {
    let supervisor: ServerSupervisor
    let model: DashboardModel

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
    }
}
