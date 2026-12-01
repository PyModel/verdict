import SwiftUI
import VerdictApplication

struct OnboardingView: View {
    let supervisor: ServerSupervisor
    let onboardingModel: ModelOnboardingModel
    let openDashboard: () -> Void
    let close: () -> Void

    @State private var step: OnboardingStep
    @State private var movesForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        supervisor: ServerSupervisor,
        onboardingModel: ModelOnboardingModel,
        start: OnboardingStep,
        openDashboard: @escaping () -> Void,
        close: @escaping () -> Void
    ) {
        self.supervisor = supervisor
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
            ZStack {
                switch step {
                case .welcome:
                    OnboardingWelcomeStep(next: { go(to: .model) })
                        .transition(transition)
                case .model:
                    OnboardingModelStep(model: onboardingModel, back: { go(to: .welcome) }, next: { go(to: .connect) })
                        .transition(transition)
                case .connect:
                    OnboardingConnectStep(supervisor: supervisor, back: { go(to: .model) }, openDashboard: finishInDashboard, done: close)
                        .transition(transition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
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

    private func finishInDashboard() {
        close()
        openDashboard()
    }
}
