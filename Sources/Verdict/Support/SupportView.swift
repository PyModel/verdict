import AppKit
import SwiftUI

struct SupportView: View {
    let openRepository: () -> Void
    let reportIssue: () -> Void
    let close: () -> Void
    let optOut: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text("Thank you for using Verdict!")
                    .font(.title2.bold())
                Text("Verdict is free and open source. If it has been useful to you, a star on GitHub helps other developers find it, and your feedback shapes what comes next.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button("Star on GitHub", systemImage: "star", action: openRepository)
                Button("Share Feedback", systemImage: "bubble.left", action: reportIssue)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            HStack {
                Button("Don't Show Again", action: optOut)
                    .buttonStyle(.link)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: close)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(width: 440)
        .background(InitialFocusClearer())
    }
}
