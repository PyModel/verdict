public enum LogLevelFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case warnings
    case errors

    public var id: Self { self }

    public func includes(_ line: LogLine) -> Bool {
        switch self {
        case .all: true
        case .warnings: line.level == .warning || line.level == .error
        case .errors: line.level == .error
        }
    }
}
