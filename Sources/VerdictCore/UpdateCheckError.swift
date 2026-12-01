import Foundation

public enum UpdateCheckError: Error, Equatable, LocalizedError {
    case badResponse
    case status(Int)

    public var errorDescription: String? {
        switch self {
        case .badResponse: "GitHub sent a release Verdict could not read."
        case .status(let code): "GitHub answered with HTTP \(code)."
        }
    }
}
