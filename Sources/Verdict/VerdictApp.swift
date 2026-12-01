import SwiftUI

@main
struct VerdictApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(
                supervisor: appDelegate.supervisor,
                downloader: appDelegate.downloader,
                updater: appDelegate.updater,
                reporter: appDelegate.reporter,
                showOnboarding: appDelegate.showOnboarding
            )
        } label: {
            MenuBarIcon(register: appDelegate.registerWindowOpener)
                .accessibilityLabel("Verdict")
        }
        .menuBarExtraStyle(.window)

        Window("Verdict", id: DashboardView.windowID) {
            DashboardView(
                supervisor: appDelegate.supervisor,
                downloader: appDelegate.downloader,
                model: appDelegate.dashboard,
                showOnboarding: appDelegate.showOnboarding
            )
        }
        .defaultSize(width: 1200, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            DashboardCommands(supervisor: appDelegate.supervisor, model: appDelegate.dashboard, reporter: appDelegate.reporter)
        }

        Window("Report an Issue", id: IssueReporter.windowID) {
            ReportIssueView(reporter: appDelegate.reporter, supervisor: appDelegate.supervisor)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Settings {
            SettingsView(supervisor: appDelegate.supervisor, updater: appDelegate.updater, reporter: appDelegate.reporter, showOnboarding: appDelegate.showOnboarding)
        }
    }
}
