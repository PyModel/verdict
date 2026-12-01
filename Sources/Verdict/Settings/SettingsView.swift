import SwiftUI
import VerdictApplication

struct SettingsView: View {
    static let width: CGFloat = 860
    static let compactWidth: CGFloat = 560

    let supervisor: ServerSupervisor
    let updater: SoftwareUpdater
    let loginItem: LoginItem
    let reporter: IssueReporter
    let showOnboarding: () -> Void

    @AppStorage(SettingsTab.storageKey) private var tab = SettingsTab.general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsPane(supervisor: supervisor, loginItem: loginItem, showOnboarding: showOnboarding)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            UpdatesPane(updater: updater)
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
                .tag(SettingsTab.updates)
            AboutPane(reporter: reporter)
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsTab.about)
        }
        .fixedSize()
        .background(InitialFocusClearer(onClose: leaveAbout))
    }

    private func leaveAbout() {
        if tab == .about { tab = .general }
    }
}
