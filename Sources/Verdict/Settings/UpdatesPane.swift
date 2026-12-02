import SwiftUI

struct UpdatesPane: View {
    @Bindable var updater: SoftwareUpdater

    private var lastCheck: String {
        updater.lastCheck.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionSpacing) {
            SettingsSection {
                LabeledContent("Version") {
                    Text(AppBuild.versionNumber)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if updater.isAvailable {
                    LabeledContent("Last checked") {
                        HStack(spacing: 12) {
                            Text(lastCheck)
                                .foregroundStyle(.secondary)
                            Button("Check Now", action: updater.checkForUpdates)
                                .controlSize(.small)
                                .disabled(!updater.canCheckForUpdates)
                        }
                    }
                } else {
                    SettingsRow {
                        Text("Updates are unavailable in this build. Signed releases from GitHub update themselves.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if updater.isAvailable {
                SettingsSection {
                    SettingsToggleRow(title: "Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                    SettingsToggleRow(title: "Download and install updates automatically", isOn: $updater.automaticallyDownloadsUpdates)
                        .disabled(!updater.allowsAutomaticUpdates)
                } footer: {
                    Text("Once a day, Verdict asks verdict.pymodel.com for a newer signed release. Nothing about you or your requests is sent.")
                }
            }
        }
        .padding(SettingsMetrics.pagePadding)
        .frame(width: SettingsView.compactWidth)
    }
}
