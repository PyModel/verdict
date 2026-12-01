import SwiftUI
import UniformTypeIdentifiers
import VerdictApplication

struct UsagePage: View {
    let model: UsageModel

    @State private var metric = UsageMetric.requests
    @State private var importing = false

    private var subtitle: String {
        guard let range = model.report?.dateRange else { return "" }
        let source = model.fileName.isEmpty ? "" : "\(model.fileName) · "
        return "Imported API usage, not Verdict traffic · \(source)\(range.lowerBound.formatted(date: .abbreviated, time: .omitted)) – \(range.upperBound.formatted(date: .abbreviated, time: .omitted))"
    }

    var body: some View {
        Group {
            if let report = model.report, !report.days.isEmpty {
                UsageCharts(report: report, metric: $metric)
            } else {
                ContentUnavailableView {
                    Label(model.error == nil ? "No Usage Imported" : "Can't Read Usage", systemImage: "chart.bar.xaxis")
                } description: {
                    Text(model.error ?? "Import a usage export (JSON) to see requests and tokens for each API key.")
                } actions: {
                    Button("Import Usage…", action: showImporter)
                }
            }
        }
        .navigationTitle("Overview")
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Import Usage…", systemImage: "square.and.arrow.down", action: showImporter)
                    .help("Import a usage export (JSON)")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: imported)
        .task {
            await model.load()
        }
    }

    private func showImporter() {
        importing = true
    }

    private func imported(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            Task { await model.importUsage(from: url) }
        case .failure(let failure):
            model.recordImportFailure(failure.localizedDescription)
        }
    }
}
