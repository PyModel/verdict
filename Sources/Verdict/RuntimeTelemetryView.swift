import SwiftUI

struct RuntimeTelemetryView: View {
    let requestTime: Duration?
    let inputTokens: Int?
    let sharesOnNetwork: Bool
    let isRunning: Bool
    let serverMemory: UInt64?
    let modelVariant: String?

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DashboardMetrics.large) { items }
                VStack(alignment: .leading, spacing: DashboardMetrics.tight) { items }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .labelStyle(TelemetryLabelStyle())
            .padding(.horizontal, DashboardMetrics.inset)
            .padding(.vertical, DashboardMetrics.small)
        }
        .background(.bar)
    }

    @ViewBuilder
    private var items: some View {
        if let requestTime {
            Label(Self.milliseconds(requestTime), systemImage: "timer")
                .help("Round trip of the last request, measured by Verdict, including HTTP")
        }
        if let inputTokens {
            Label("\(inputTokens) tokens in", systemImage: "text.word.spacing")
                .help("Input tokens the server reported for the last request")
        }
        Label(sharesOnNetwork ? "Network 0.0.0.0" : "Local only", systemImage: sharesOnNetwork ? "network" : "lock")
            .help(sharesOnNetwork ? "The server listens on every interface" : "The server listens on 127.0.0.1 only")
        Spacer(minLength: 0)
        if let serverMemory {
            Label("Server \(serverMemory.formatted(.byteCount(style: .memory)))", systemImage: "memorychip")
                .help("Physical footprint of the llama-server process")
        } else if !isRunning {
            Label("Server not running", systemImage: "memorychip")
        }
        if let modelVariant {
            Label(modelVariant, systemImage: "cpu")
                .help("Model quantization")
        }
    }

    static func milliseconds(_ duration: Duration) -> String {
        let components = duration.components
        let ms = Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        return "\(Int(ms.rounded())) ms"
    }
}

private struct TelemetryLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: DashboardMetrics.tight) {
            configuration.icon
                .imageScale(.small)
            configuration.title
                .monospacedDigit()
        }
    }
}
