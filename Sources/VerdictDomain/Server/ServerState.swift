public enum ServerState: Equatable, Sendable {
    case stopped
    case loading
    case ready(images: Bool)
    case restarting(attempt: Int, of: Int)
    case failed(String)

    public var summary: String {
        switch self {
        case .stopped: "Stopped"
        case .loading: "Loading model…"
        case .ready(images: true): "Ready (text + images)"
        case .ready(images: false): "Ready (text only)"
        case .restarting(let attempt, let limit): "Server stopped, restarting (\(attempt) of \(limit))…"
        case .failed(let reason): reason
        }
    }
}

extension ServerState {
    public var isRunning: Bool {
        switch self {
        case .loading, .ready, .restarting: true
        case .stopped, .failed: false
        }
    }

    public var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}
