import SwiftUI
import VerdictCore

struct PanelHeader: View {
    let state: ServerState
    let url: URL

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title)
                .foregroundStyle(.tint)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(state.indicatorColor)
                        .frame(width: 9, height: 9)
                        .overlay { Circle().stroke(.background, lineWidth: 1.5) }
                        .offset(x: 2, y: -2)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.summary)
                    .font(.headline)
                    .lineLimit(2)
                Text(url.absoluteString)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

private extension ServerState {
    var indicatorColor: Color {
        switch self {
        case .ready: .green
        case .loading, .restarting: .yellow
        case .failed: .red
        case .stopped: .gray
        }
    }
}
