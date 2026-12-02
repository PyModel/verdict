import SwiftUI
import VerdictApplication

struct SettingsView: View {
    static let width: CGFloat = 860
    static let compactWidth: CGFloat = 560
    static let height: CGFloat = 516

    let supervisor: ServerSupervisor
    let updater: SoftwareUpdater
    let loginItem: LoginItem
    let reporter: IssueReporter
    let showOnboarding: () -> Void

    @AppStorage(SettingsTab.storageKey) private var tab = SettingsTab.general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsPane(supervisor: supervisor, loginItem: loginItem, showOnboarding: showOnboarding)
                .frame(width: Self.width, height: Self.height, alignment: .top)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            UpdatesPane(updater: updater)
                .frame(width: Self.width, height: Self.height, alignment: .top)
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
                .tag(SettingsTab.updates)
            AboutPane(reporter: reporter)
                .frame(width: Self.width, height: Self.height, alignment: .top)
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsTab.about)
        }
        .hidesSettingsScrollEdge()
        .fixedSize()
        .background(InitialFocusClearer(onClose: leaveAbout))
    }

    private func leaveAbout() {
        if tab == .about { tab = .general }
    }
}

private extension View {
    @ViewBuilder func hidesSettingsScrollEdge() -> some View {
        if #available(macOS 26, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}
