import Foundation

public enum UsageReportError: Error, Equatable, LocalizedError {
    case unreadable
    case invalidDay(String)
    case negativeCount(String)
    case countTooLarge(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable: "The file is not a usage export: expected a JSON list of daily rows with day, apiKeyId, requests, inputTokens and outputTokens."
        case .invalidDay(let day): "The usage export has a row with an invalid day, \(day)."
        case .negativeCount(let day): "The usage export has a negative count on \(day)."
        case .countTooLarge(let agent): "The usage export's counts for \(agent) are too large to add up."
        }
    }
}
