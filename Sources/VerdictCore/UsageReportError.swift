import Foundation

public enum UsageReportError: Error, Equatable, LocalizedError {
    case unreadable
    case invalidDay(String)
    case negativeCount(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable: "The file is not a usage export: expected a JSON list of daily rows with day, apiKeyId, requests, inputTokens and outputTokens."
        case .invalidDay(let day): "The usage export has a row with an invalid day, \(day)."
        case .negativeCount(let day): "The usage export has a negative count on \(day)."
        }
    }
}
