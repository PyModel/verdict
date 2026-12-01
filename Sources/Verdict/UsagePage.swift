import SwiftUI
import UniformTypeIdentifiers
import VerdictCore

struct UsagePage: View {
    @AppStorage("usageFileName") private var fileName = ""
    @AppStorage("usageFilePath") private var legacyFilePath = ""
    @State private var report: UsageReport?
    @State private var error: String?
    @State private var metric = UsageMetric.requests
    @State private var importing = false
    @State private var imports = 0

    private var subtitle: String {
        guard let range = report?.dateRange else { return "" }
        let source = fileName.isEmpty ? "" : "\(fileName) · "
        return "Imported API usage, not Verdict traffic · \(source)\(range.lowerBound.formatted(date: .abbreviated, time: .omitted)) – \(range.upperBound.formatted(date: .abbreviated, time: .omitted))"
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
        .task(id: imports) {
            await load()
        }
    }

    private func showImporter() {
        importing = true
    }

    private func imported(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            Task { await importUsage(from: url) }
        case .failure(let failure):
            error = failure.localizedDescription
        }
    }

    private func importUsage(from url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            report = try await Task.detached { try UsageReport.importFile(url) }.value
            fileName = url.lastPathComponent
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func load() async {
        if !legacyFilePath.isEmpty {
            let legacy = URL(filePath: legacyFilePath)
            legacyFilePath = ""
            if !FileManager.default.fileExists(atPath: UsageReport.storedURL.path(percentEncoded: false)) {
                await importUsage(from: legacy)
                return
            }
        }
        guard FileManager.default.fileExists(atPath: UsageReport.storedURL.path(percentEncoded: false)) else { return }
        do {
            report = try await Task.detached { try UsageReport.load() }.value
            error = nil
        } catch {
            report = nil
            self.error = error.localizedDescription
        }
    }
}
