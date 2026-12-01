import SwiftUI
import VerdictCore

extension ServerState {
    var indicatorColor: Color {
        switch self {
        case .ready: .green
        case .loading, .restarting: .yellow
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

    var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}
