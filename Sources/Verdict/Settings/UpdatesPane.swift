import SwiftUI

struct UpdatesPane: View {
    @Bindable var updater: SoftwareUpdater

    private var lastCheck: String {
        updater.lastCheck.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never"
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: AppBuild.versionLine)
                if updater.isAvailable {
                    LabeledContent("Last checked") {
                        HStack(spacing: 12) {
                            Text(lastCheck)
                            Button("Check Now", action: updater.checkForUpdates)
                                .controlSize(.small)
                                .disabled(!updater.canCheckForUpdates)
                        }
                    }
                } else {
                    Text("Updates are unavailable in this build. Signed releases from GitHub update themselves.")
                        .foregroundStyle(.secondary)
                }
            }
            if updater.isAvailable {
                Section {
                    Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                    Toggle("Download and install updates automatically", isOn: $updater.automaticallyDownloadsUpdates)
                        .disabled(!updater.allowsAutomaticUpdates)
                } footer: {
                    Text("Once a day, Verdict asks verdict.pymodel.com for a newer signed release. Nothing about you or your requests is sent.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: SettingsView.compactWidth)
    }
}
