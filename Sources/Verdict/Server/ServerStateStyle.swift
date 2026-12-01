import SwiftUI
import VerdictDomain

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
        case .ready: "checkmark"
        case .loading, .restarting: "hourglass"
        case .failed: "exclamationmark.triangle"
        case .stopped: "stop"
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
}
