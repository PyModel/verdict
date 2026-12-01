import AppKit
import SwiftUI
import VerdictApplication
import VerdictDomain

struct AboutPane: View {
    let reporter: IssueReporter

    @Environment(\.openWindow) private var openWindow
    @Environment(\.desktopServices) private var desktop

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
                .accessibilityHidden(true)
            VStack(spacing: 5) {
                Text("Verdict")
                    .font(.largeTitle.bold())
                Text(AppBuild.versionLine)
                    .foregroundStyle(.secondary)
                Text("Check what coding agents claim, with a model on this Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 5) {
                Label("Local Only", systemImage: "lock")
                    .bold()
                Text("Verdict answers every request with the model on this Mac. It goes online only to download the model from Hugging Face, to check verdict.pymodel.com for updates, and to send crash summaries if you turn that on.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 420)
            .padding(.top, 14)
            HStack(spacing: 8) {
                Button("GitHub", action: desktop.openRepository)
                Button("Report an Issue", action: openNewIssue)
            }
            .buttonStyle(.bordered)
            VStack(spacing: 2) {
                Text("Made by PyModel LLC. Runs llama.cpp (MIT); updates by Sparkle (MIT); agent icons by LobeHub (MIT).")
                    .fixedSize(horizontal: false, vertical: true)
                if let copyright = AppBuild.copyright {
                    Text(copyright)
                }
            }
            .font(.callout)
            .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 440)
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    private func openNewIssue() {
        reporter.start(kind: .bug)
        openWindow(id: IssueReporter.windowID)
    }
}
