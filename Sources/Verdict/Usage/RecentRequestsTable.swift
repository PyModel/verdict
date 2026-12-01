import SwiftUI
import VerdictDomain

struct RecentRequestsTable: View {
    let requests: [AgentRequest]

    var body: some View {
        Table(requests) {
            TableColumn("Time") { request in
                Text(request.time, format: .dateTime.month(.abbreviated).day().hour().minute().second())
                    .monospacedDigit()
            }
            .width(min: 120, ideal: 150)
            TableColumn("Agent") { request in
                HStack(spacing: DashboardMetrics.small) {
                    AgentLabel(name: request.agent, icon: request.agentIcon)
                    if request.fromNetwork {
                        Image(systemName: "network")
                            .foregroundStyle(.secondary)
                            .help("From another device on your network")
                            .accessibilityLabel("From the network")
                    }
                }
            }
            .width(min: 140, ideal: 180)
            TableColumn("Result") { request in
                Label {
                    Text(request.succeeded ? "OK" : "\(request.status) \(request.errorType ?? "error")")
                } icon: {
                    Image(systemName: request.succeeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(request.succeeded ? .green : .red)
                }
            }
            .width(min: 80, ideal: 140)
            TableColumn("Questions") { request in
                Text(request.questions, format: .number)
                    .monospacedDigit()
            }
            .width(min: 60, ideal: 70)
            TableColumn("Tokens") { request in
                Text(request.inputTokens, format: .number)
                    .monospacedDigit()
            }
            .width(min: 60, ideal: 80)
            TableColumn("Took") { request in
                Text(request.durationMilliseconds.map(RequestTiming.format) ?? "–")
                    .monospacedDigit()
            }
            .width(min: 60, ideal: 70)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .frame(height: 300)
    }
}
