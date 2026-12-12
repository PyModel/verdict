import SwiftUI
import UniformTypeIdentifiers
import VerdictApplication
import VerdictDomain

struct DecisionToolsMenu: View {
    let supervisor: ServerSupervisor
    let model: DashboardModel
    let isImporting: Bool

    @Environment(\.desktopServices) private var desktop
    @State private var batch = false
    @State private var restoring: DashboardModel.SavedRun?
    @State private var copying: DecisionCode?
    @State private var busy = false
    @State private var failure: String?

    private var mode: VerificationMode { model.mode }
    private var draft: VerificationDraft { model.draft(for: mode) }
    private var questions: [DecisionQuestion]? { draft.questionSet.resolve(defaults: mode.defaultQuestions(for: draft)) }
    private var completed: CompletedRun? {
        if case .finished(let run) = model.run(for: mode) { run } else { nil }
    }

    var body: some View {
        Menu("Decision Tools", systemImage: "ellipsis.circle") {
            if mode == .decide {
                Button("Batch Decisions…") { batch = true }
                    .disabled(questions == nil)
                Divider()
            }
            Menu("Copy Request Code") {
                ForEach(DecisionCode.allCases, id: \.self) { language in
                    Button(language.rawValue) {
                        if draft.images.isEmpty { copy(language) } else { copying = language }
                    }
                }
            }
            .disabled(!model.canRun(mode))
            Button("Export Result as JSON…") { export() }.disabled(completed == nil)
            Divider()
            Button("Keep Result Until Quit") { model.keepResult(mode) }
                .disabled(completed == nil)
            Menu("Restore a Result") {
                ForEach(model.savedRuns) { item in
                    Button("\(item.mode.title) · \(item.run.completedAt.formatted(date: .omitted, time: .standard))") {
                        restoring = item
                    }
                    .disabled(model.run(for: item.mode).isRunning)
                }
                Divider()
                Button("Clear Kept Results") { model.clearSavedRuns() }
            }
            .disabled(model.savedRuns.isEmpty)
        }
        .disabled(busy || isImporting)
        .sheet(isPresented: $batch) {
            if let questions {
                DecisionBatchSheet(supervisor: supervisor, gateway: model.gateway, questions: questions)
            }
        }
        .alert("Restore this result?", isPresented: presented($restoring), presenting: restoring) { item in
            Button("Restore", role: .destructive) {
                guard !isImporting else { return }
                model.restore(item)
            }
            .disabled(isImporting)
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("This replaces the \(item.mode.title) draft and result. Run it again to get a new answer.")
        }
        .alert("Copy image data?", isPresented: presented($copying), presenting: copying) { language in
            Button("Copy") { copy(language) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The code includes your text and all attached images. Other apps may read the clipboard.")
        }
        .alert("Could not finish", isPresented: presented($failure)) {
            Button("OK") {}
        } message: { Text(failure ?? "") }
    }

    private func presented<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func copy(_ language: DecisionCode) {
        guard let request = mode.request(from: draft) else { return }
        let config = supervisor.config
        busy = true
        Task {
            defer { busy = false }
            do {
                desktop.copyToClipboard(try await language.render(request, config: config))
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    private func export() {
        guard let completed else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "verdict-\(mode.rawValue).json"
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try completed.response.rawJSON.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}
