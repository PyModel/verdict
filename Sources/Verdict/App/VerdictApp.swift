import SwiftUI
import VerdictApplication

@main
struct VerdictApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private var container: AppContainer { appDelegate.container }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(
                supervisor: container.supervisor,
                downloader: container.downloader,
                updater: container.updater,
                reporter: container.reporter,
                showOnboarding: { appDelegate.showOnboarding(selecting: nil) }
            )
            .environment(\.desktopServices, container.desktop)
        } label: {
            MenuBarIcon(register: appDelegate.registerWindowOpener)
                .accessibilityLabel("Verdict")
        }
        .menuBarExtraStyle(.window)

        Window("Verdict", id: DashboardView.windowID) {
            DashboardView(
                supervisor: container.supervisor,
                downloader: container.downloader,
                model: container.dashboard,
                usage: container.usage,
                serverLog: container.serverLog,
                showOnboarding: { appDelegate.showOnboarding(selecting: $0) }
            )
            .environment(\.desktopServices, container.desktop)
        }
        .defaultSize(width: 1200, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            DashboardCommands(
                supervisor: container.supervisor,
                model: container.dashboard,
                reporter: container.reporter,
                desktop: container.desktop
            )
        }

        Window("Report an Issue", id: ReportIssueView.windowID) {
            ReportIssueView(reporter: container.reporter, supervisor: container.supervisor)
                .environment(\.desktopServices, container.desktop)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Settings {
            SettingsView(
                supervisor: container.supervisor,
                updater: container.updater,
                reporter: container.reporter,
                showOnboarding: { appDelegate.showOnboarding(selecting: nil) }
            )
            .environment(\.desktopServices, container.desktop)
        }
    }
}
