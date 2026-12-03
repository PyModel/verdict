enum OnboardingStep: Int, CaseIterable, Comparable {
    case welcome
    case model

    static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
