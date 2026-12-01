import SwiftUI
import VerdictCore

struct ServerStatusLabel: View {
    let state: ServerState
    let endpoint: URL

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: state.symbolName)
                .foregroundStyle(state.indicatorColor)
            Text(state.shortTitle)
            Text(verbatim: "· \(endpoint.host() ?? ""):\(endpoint.port ?? 0)")
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.shortTitle), \(endpoint.absoluteString)")
        .help(state.summary)
    }
}
