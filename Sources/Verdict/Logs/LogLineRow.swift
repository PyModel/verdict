import SwiftUI
import VerdictDomain

struct LogLineRow: View {
    let line: LogLine

    private var tint: Color {
        switch line.level {
        case .error: .red
        case .warning: .orange
        case .info, .debug, nil: .secondary
        }
    }

    private var symbolName: String {
        switch line.level {
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .info: "info.circle"
        case .debug: "ladybug"
        case nil: "text.alignleft"
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DashboardMetrics.medium) {
            Image(systemName: symbolName)
                .foregroundStyle(tint)
                .frame(width: 16)
                .accessibilityLabel(line.level.map { String(describing: $0) } ?? "output")
            Text(line.time ?? "")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 96, alignment: .leading)
            Text(line.source ?? "")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .leading)
            Text(line.message)
                .font(.callout.monospaced())
                .foregroundStyle(line.level == .error ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
    }
}
