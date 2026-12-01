import AppKit
import SwiftUI

struct SupportView: View {
    static let coffeeURL = URL(string: "https://buymeacoffee.com/mohamedelkholy")!
    static let coffeeYellow = Color(red: 1, green: 0.867, blue: 0)

    let open: (URL) -> Void
    let repositoryURL: URL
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
                Text("Verdict is free and open source. If it has been useful to you, a star on GitHub helps other developers find it, and a coffee helps keep it going.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button { open(repositoryURL) } label: {
                    Label("Star on GitHub", systemImage: "star")
                }
                Button { open(Self.coffeeURL) } label: {
                    Label {
                        Text("Buy Me a Coffee")
                    } icon: {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.caption)
                            .foregroundStyle(.black)
                            .frame(width: 20, height: 20)
                            .background(Self.coffeeYellow, in: .circle)
                    }
                }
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
