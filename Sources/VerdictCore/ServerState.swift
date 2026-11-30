public enum ServerState: Equatable, Sendable {
    case stopped
    case loading
    case ready(images: Bool)
    case failed(String)

    public var summary: String {
        switch self {
        case .stopped: "Stopped"
        case .loading: "Loading model…"
        case .ready(images: true): "Ready (text + images)"
        case .ready(images: false): "Ready (text only)"
        case .failed(let reason): reason
        }
    }
}
