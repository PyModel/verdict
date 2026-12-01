import SwiftUI
import VerdictDomain

enum UsageMetric: String, CaseIterable, Identifiable {
    case requests
    case inputTokens
    case outputTokens

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .requests: "Requests"
        case .inputTokens: "Input Tokens"
        case .outputTokens: "Output Tokens"
        }
    }

    var axisLabel: String {
        switch self {
        case .requests: "Requests"
        case .inputTokens: "Input tokens"
        case .outputTokens: "Output tokens"
        }
    }

    func value(_ day: UsageDay) -> Int {
        switch self {
        case .requests: day.requests
        case .inputTokens: day.inputTokens
        case .outputTokens: day.outputTokens
        }
    }

    func value(_ total: UsageTotal) -> Int {
        switch self {
        case .requests: total.requests
        case .inputTokens: total.inputTokens
        case .outputTokens: total.outputTokens
        }
    }
}
