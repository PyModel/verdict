import SwiftUI
import VerdictApplication

struct OnboardingTokenSection: View {
    @Bindable var model: ModelOnboardingModel

    private static let tokensURL = URL(string: "https://huggingface.co/settings/tokens")!

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            Button {
                model.showsToken.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.hasSavedToken ? "key.fill" : "key")
                    Text("Hugging Face token")
                    Image(systemName: model.showsToken ? "chevron.up" : "chevron.down")
                        .imageScale(.small)
                }
                .font(.callout.weight(.regular))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .accessibilityLabel("Hugging Face token")
            .accessibilityValue(model.showsToken ? "Expanded" : "Collapsed")
            .help(model.hasSavedToken ? "Manage your saved token" : "Optional: add a token for higher download limits")
            if model.showsToken { tokenFields }
        }
    }

    private var tokenFields: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if model.hasSavedToken {
                HStack {
                    Text("A token is saved in your keychain.")
                    Spacer()
                    Button("Remove", role: .destructive, action: model.removeToken)
                }
            } else {
                SecureField("Access token", text: $model.tokenField, prompt: Text(verbatim: "hf_…"))
                    .disabled(model.isBusy)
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
