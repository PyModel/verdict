import AppKit
import SwiftUI
import VerdictDomain

struct OnboardingWelcomeStep: View {
    let needsDownload: Bool
    let next: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: DashboardMetrics.small) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Welcome to Verdict")
                    .font(.largeTitle.bold())
                Text("A local judge for your apps and coding agents.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.top, DashboardMetrics.large)

            VStack(alignment: .leading, spacing: DashboardMetrics.large) {
                OnboardingFeatureRow(
                    symbol: "lock.shield",
                    title: "Runs on this Mac",
                    detail: "The model answers on your Mac. Questions and evidence stay here unless you turn on network access."
                )
                OnboardingFeatureRow(
                    symbol: "checkmark.seal",
                    title: "Answers you can act on",
                    detail: "Yes/no, choice and score questions come back with a probability for every option."
                )
                OnboardingFeatureRow(
                    symbol: "puzzlepiece.extension",
                    title: "Works with your agents",
                    detail: "Claude Code, Codex, Cursor and others connect through MCP in two steps."
                )
            }
            .frame(maxWidth: 420, alignment: .leading)
            .padding(.top, DashboardMetrics.inset)

            Spacer(minLength: DashboardMetrics.inset)

            HStack {
                Spacer()
                if needsDownload {
                    Text(ModelRelease.deciderFlash.downloadSize.formatted(.byteCount(style: .file)))
                        .foregroundStyle(.secondary)
                }
                Button(needsDownload ? "Download Decider Flash" : "Start Decider Flash", action: next)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
    }
}
