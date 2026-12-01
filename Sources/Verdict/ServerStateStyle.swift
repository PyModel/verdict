import SwiftUI
import VerdictCore

extension ServerState {
    var indicatorColor: Color {
        switch self {
        case .ready: .green
        case .loading, .restarting: .orange
        case .failed: .red
        case .stopped: .gray
        }
    }

    var symbolName: String {
        switch self {
        case .ready: "checkmark.circle"
        case .loading, .restarting: "hourglass"
        case .failed: "exclamationmark.triangle"
        case .stopped: "stop.circle"
        }
    }

    var shortTitle: String {
        switch self {
        case .ready: "Server Ready"
        case .loading: "Loading Model"
        case .restarting: "Restarting"
        case .failed: "Server Error"
        case .stopped: "Server Stopped"
        }
    }

    var statusTitle: String {
        switch self {
        case .ready: "Running"
        case .loading: "Starting"
        case .restarting: "Restarting"
        case .failed: "Failed"
        case .stopped: "Stopped"
        }
    }

    var statusDetail: String {
        switch self {
        case .ready: "Ready for requests"
        case .loading: "Loading the model…"
        case .restarting(let attempt, let limit): "Restarting after a stop (\(attempt) of \(limit))…"
        case .failed(let reason): reason
        case .stopped: "Not serving requests"
        }
    }

    var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}
