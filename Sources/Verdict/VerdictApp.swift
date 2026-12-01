import SwiftUI

@main
struct VerdictApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Verdict", systemImage: "checkmark.seal") {
            MenuContent(
                supervisor: appDelegate.supervisor,
                downloader: appDelegate.downloader,
                showOnboarding: appDelegate.showOnboarding
            )
        }
        .menuBarExtraStyle(.window)
    }
}
