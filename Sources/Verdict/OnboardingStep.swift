enum OnboardingStep: Int, CaseIterable, Comparable {
    case welcome
    case model
    case connect

    static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
