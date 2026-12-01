import SwiftUI

@main
struct VerdictApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(
                supervisor: appDelegate.supervisor,
                downloader: appDelegate.downloader,
                updates: appDelegate.updates,
                showOnboarding: appDelegate.showOnboarding
            )
        } label: {
            MenuBarIcon(register: appDelegate.registerDashboardOpener)
                .accessibilityLabel("Verdict")
        }
        .menuBarExtraStyle(.window)

        Window("Verdict", id: DashboardView.windowID) {
            DashboardView(supervisor: appDelegate.supervisor, model: appDelegate.dashboard, showOnboarding: appDelegate.showOnboarding)
        }
        .defaultSize(width: 1200, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            DashboardCommands(supervisor: appDelegate.supervisor, model: appDelegate.dashboard)
        }

        Settings {
            SettingsView(supervisor: appDelegate.supervisor, updates: appDelegate.updates, showOnboarding: appDelegate.showOnboarding)
        }
    }
}
