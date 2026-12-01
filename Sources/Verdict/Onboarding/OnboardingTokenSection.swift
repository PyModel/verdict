import SwiftUI
import VerdictApplication

struct OnboardingTokenSection: View {
    @Bindable var model: ModelOnboardingModel

    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if model.hasSavedToken {
                HStack {
                    Text("A token is saved in your keychain.")
                    Spacer()
                    Button("Remove", role: .destructive, action: model.removeToken)
                }
            } else {
                SecureField("Access token", text: $model.tokenField, prompt: Text(verbatim: "hf_…"))
                    .disabled(model.downloader.isBusy)
            }
            Text("Signed-in downloads get higher rate limits. The token is kept in your keychain and sent only to huggingface.co.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Create a read token", destination: Self.tokensURL)
                .font(.footnote)
        }
    }
}
