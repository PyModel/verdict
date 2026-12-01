import VerdictCore

enum LogLevelFilter: String, CaseIterable, Identifiable {
    case all
    case warnings
    case errors

    var id: Self { self }

    func includes(_ line: LogLine) -> Bool {
        switch self {
        case .all: true
        case .warnings: line.level == .warning || line.level == .error
        case .errors: line.level == .error
        }
    }
}
