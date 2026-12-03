import SwiftUI
import UniformTypeIdentifiers
import VerdictApplication
import VerdictDomain

struct UsageHistoryMenu: View {
    let model: UsageModel

    @State private var isExporting = false
    @State private var confirmingClear = false
    @State private var failure: String?

    var body: some View {
        UsageHistoryPullDown(export: exportUsage, confirmClear: { confirmingClear = true })
        .help("Export or clear usage history")
        .disabled(!model.hasRequests || model.isClearing || isExporting)
        .confirmationDialog("Clear all usage history?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear All Usage", role: .destructive) {
                Task {
                    do { try await model.clearUsage() }
                    catch { failure = error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes usage for every agent and date on this Mac. New requests will still be recorded.")
        }
        .alert("Usage History", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func exportUsage() {
        guard !isExporting else { return }
        isExporting = true
        let snapshot = UsageExport(requests: model.requestsForExport)
        let window = NSApp.mainWindow
        Task { @MainActor in
            defer { isExporting = false }
            let panel = NSSavePanel()
            panel.title = "Export Usage History"
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "Verdict Usage.json"
            panel.canCreateDirectories = true
            let response = if let window { await panel.beginSheetModal(for: window) } else { await panel.begin() }
            guard response == .OK, let url = panel.url else { return }
            do { try await snapshot.write(to: url) }
            catch { failure = error.localizedDescription }
        }
    }
}

struct UsageExport: Sendable {
    let requests: [AgentRequest]

    @concurrent
    func write(to url: URL) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(requests).write(to: url, options: .atomic)
    }
}
