import SwiftUI

struct OnboardingHeader: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Welcome to Verdict")
                .font(.title2.bold())
            Text("Verdict serves a local decision model to your apps and agents.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 24)
        .padding(.horizontal)
    }
}
