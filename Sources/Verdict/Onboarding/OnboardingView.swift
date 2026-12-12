import SwiftUI
import VerdictApplication
import VerdictDomain

struct OnboardingView: View {
    let onboardingModel: ModelOnboardingModel
    let openDashboard: (DashboardDestination) -> Void
    let close: () -> Void

    @AppStorage(OverviewSetupView.skippedKey) private var skippedSetup = false
    @State private var step: OnboardingStep
    @State private var movesForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        onboardingModel: ModelOnboardingModel,
        start: OnboardingStep,
        openDashboard: @escaping (DashboardDestination) -> Void,
        close: @escaping () -> Void
    ) {
        self.onboardingModel = onboardingModel
        self.openDashboard = openDashboard
        self.close = close
        _step = State(initialValue: start)
    }

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movesForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: movesForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    var body: some View {
        VStack(spacing: DashboardMetrics.large) {
            OnboardingStepIndicator(current: step)
                .frame(maxWidth: .infinity, minHeight: 32)
                .overlay(alignment: .trailing) {
                    Button("Skip setup") {
                        skippedSetup = true
                        finishInDashboard(.usage)
                    }
                    .buttonStyle(.bordered)
                }
            ZStack {
                switch step {
                case .welcome:
                    OnboardingWelcomeStep(needsDownload: onboardingModel.rowStatus(for: .deciderFlash) == .notDownloaded) {
                        go(to: .model)
                        onboardingModel.startFirstRun()
                    }
                    .transition(transition)
                case .model:
                    OnboardingModelStep(model: onboardingModel, back: { go(to: .welcome) }, next: { finishInDashboard(.agents) })
                        .transition(transition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onboardingActions()
        .padding(DashboardMetrics.inset)
        .frame(width: 600, height: 600)
        .clipped()
    }

    private func go(to next: OnboardingStep) {
        movesForward = next > step
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
            step = next
        }
    }

    private func finishInDashboard(_ destination: DashboardDestination) {
        close()
        openDashboard(destination)
    }
}
