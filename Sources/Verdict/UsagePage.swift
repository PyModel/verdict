import SwiftUI
import UniformTypeIdentifiers
import VerdictCore

struct UsagePage: View {
    @AppStorage("usageFilePath") private var filePath = ""
    @State private var report: UsageReport?
    @State private var error: String?
    @State private var metric = UsageMetric.requests
    @State private var importing = false
    @State private var imports = 0

    private var fileURL: URL? {
        filePath.isEmpty ? nil : URL(filePath: filePath)
    }

    private var subtitle: String {
        guard let fileURL, let range = report?.dateRange else { return "" }
        return "Imported API usage, not Verdict traffic · \(fileURL.lastPathComponent) · \(range.lowerBound.formatted(date: .abbreviated, time: .omitted)) – \(range.upperBound.formatted(date: .abbreviated, time: .omitted))"
    }

    var body: some View {
        Group {
            if let report, !report.days.isEmpty {
                UsageCharts(report: report, metric: $metric)
            } else {
                ContentUnavailableView {
                    Label(error == nil ? "No Usage Imported" : "Can't Read Usage", systemImage: "chart.bar.xaxis")
                } description: {
                    Text(error ?? "Import a usage export (JSON) to see requests and tokens for each API key.")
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
        .task(id: "\(imports):\(filePath)") {
            await load()
        }
    }

    private func showImporter() {
        importing = true
    }

    private func imported(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            filePath = url.path(percentEncoded: false)
            imports += 1
        case .failure(let failure): error = failure.localizedDescription
        }
    }

    private func load() async {
        guard let fileURL else { return }
        let access = fileURL.startAccessingSecurityScopedResource()
        defer { if access { fileURL.stopAccessingSecurityScopedResource() } }
        do {
            report = try await Task.detached { try UsageReport.load(fileURL) }.value
            error = nil
        } catch {
            report = nil
            self.error = error.localizedDescription
        }
    }
}
