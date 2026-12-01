import Foundation

public enum CrashTelemetryError: Error, LocalizedError, Equatable {
    case rejected(Int)

    public var errorDescription: String? {
        switch self {
        case .rejected(let status): "The crash report service answered with status \(status)."
        }
    }
}
