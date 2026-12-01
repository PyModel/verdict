import SwiftUI
import VerdictDomain

enum UsageMetric: String, CaseIterable, Identifiable {
    case requests
    case tokens
    case failures

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .requests: "Requests"
        case .tokens: "Tokens"
        case .failures: "Failures"
        }
    }

    var axisLabel: String {
        switch self {
        case .requests: "Requests"
        case .tokens: "Tokens"
        case .failures: "Failures"
        }
    }

    func value(_ bucket: UsageBucket) -> Int {
        switch self {
        case .requests: bucket.requests
        case .tokens: bucket.tokens
        case .failures: bucket.failures
        }
    }
}

extension UsageRange {
    var title: LocalizedStringKey {
        switch self {
        case .day: "24 Hours"
        case .week: "7 Days"
        case .month: "30 Days"
        case .all: "All"
        }
    }
}
