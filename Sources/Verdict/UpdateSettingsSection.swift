import AppKit
import SwiftUI
import VerdictCore

struct UpdateSettingsSection: View {
    @Bindable var updates: UpdateModel

    private var statusText: String {
        switch updates.status {
        case .idle: "Not checked yet"
        case .checking: "Checking…"
        case .finished(.available(let release), _): "Verdict \(release.version) is available"
        case .finished(.upToDate, let date): "Up to date · checked \(date.formatted(date: .omitted, time: .shortened))"
        case .finished(.noReleases, let date): "No releases published yet · checked \(date.formatted(date: .omitted, time: .shortened))"
        case .failed(let message): message
        }
    }

    var body: some View {
        Section("Updates") {
            LabeledContent("Version", value: updates.currentVersion)
            Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
            LabeledContent("Status") {
                Text(statusText)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Check Now", action: checkNow)
                    .disabled(updates.status == .checking)
                if let release = updates.available {
                    Button("Download \(release.version)") { NSWorkspace.shared.open(release.downloadURL ?? release.pageURL) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func checkNow() {
        Task { await updates.check() }
    }
}
