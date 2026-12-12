import SwiftUI
import UniformTypeIdentifiers
import VerdictApplication
import VerdictDomain

struct DecisionBatchSheet: View {
    let supervisor: ServerSupervisor
    let gateway: any DecisionsGateway
    let questions: [DecisionQuestion]

    @Environment(\.dismiss) private var dismiss
    @State private var input: URL?
    @State private var resume: URL?
    @State private var baseline: URL?
    @State private var output: URL?
    @State private var progress: DecisionBatchRun.Progress?
    @State private var task: Task<Void, Never>?
    @State private var picking = false
    @State private var notice: String?

    private var running: Bool { task != nil }
    private var model: String {
        [supervisor.config.modelAlias, supervisor.config.modelVariant].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Batch decisions") {
                    LabeledContent("Model", value: model)
                    LabeledContent("First question", value: questions.first?.title ?? "Missing")
                        .lineLimit(2)
                    if progress == nil {
                        Text("Run all questions on each text. Add a label to check the first answer. Use true or false for yes or no.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                if let progress { report(progress) }
                Section {
                    fileRow("Input", url: $input)
                    fileRow("Resume from", url: $resume)
                    fileRow("Compare with", url: $baseline)
                } footer: {
                    Text("Choose a CSV or JSONL file with text and an optional label. Limit 10,000 rows and 16 MB. Resume and compare accept previous JSONL results.")
                }
                .disabled(running || picking)
            }
            .formStyle(.grouped)
            if let progress {
                ProgressView(value: Double(progress.summary.completed), total: Double(progress.total)) {
                    Text("\(progress.summary.completed) of \(progress.total) processed · \(progress.summary.failed) failed")
                }
                .padding([.horizontal, .bottom], DashboardMetrics.large)
            } else if running {
                ProgressView("Checking files…").controlSize(.small).padding(.bottom)
            }
            if let notice {
                Text(notice).foregroundStyle(.secondary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], DashboardMetrics.large)
            } else if !supervisor.state.isReady {
                Text("Start Verdict to run a batch.").padding(.bottom)
            }
            Divider()
            HStack {
                if let output {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([output]) }
                }
                Spacer()
                if running {
                    Button("Pause") { task?.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(resume == nil ? "Run Batch…" : "Resume…") { chooseOutput() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(input == nil || questions.isEmpty || !supervisor.state.isReady)
                }
            }
            .disabled(picking)
            .padding(DashboardMetrics.large)
        }
        .frame(width: 570, height: 545)
        .background(Color(nsColor: .windowBackgroundColor))
        .interactiveDismissDisabled(running || picking)
        .onDisappear { task?.cancel() }
    }

    private func fileRow(_ title: String, url: Binding<URL?>) -> some View {
        LabeledContent(title) {
            if let file = url.wrappedValue {
                Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle).help(file.path)
                Button("Clear", systemImage: "xmark.circle.fill") {
                    url.wrappedValue = nil
                    resetReport()
                }
                .labelStyle(.iconOnly).buttonStyle(.plain)
                .accessibilityLabel("Clear \(title)")
            }
            Button("Choose…") {
                picking = true
                Task {
                    defer { picking = false }
                    let panel = NSOpenPanel()
                    panel.title = title
                    panel.allowedContentTypes = [.data]
                    guard let file = await select(panel) else { return }
                    url.wrappedValue = file
                    resetReport()
                }
            }
            .accessibilityLabel("Choose \(title)")
        }
    }

    @ViewBuilder
    private func report(_ progress: DecisionBatchRun.Progress) -> some View {
        let summary = progress.summary
        Section {
            if summary.evaluation.labeled > 0 {
                metrics("Labeled rows", summary.evaluation)
            }
            if summary.unknownLabels > 0 {
                Text("Excluded \(summary.unknownLabels) unrecognized labels.")
            }
            if let model = progress.baselineModel {
                Text("\(summary.changed) changed answers across \(summary.compared) pairs with \(model)")
                if summary.paired.labeled > 0 {
                    metrics("Baseline · \(model)", summary.baseline)
                    metrics("Current", summary.paired)
                    Text("\(summary.regressionRows.count) regressions · \(summary.improvements) improvements")
                    if !summary.regressionRows.isEmpty {
                        let firstRows = summary.regressionRows.prefix(10).map(String.init).joined(separator: ", ")
                        LabeledContent(summary.regressionRows.count > 10 ? "First 10 regression rows" : "Regression rows") {
                            Text(firstRows).textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    private func metrics(_ name: String, _ scores: BatchEvaluation) -> some View {
        let format = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))
        return LabeledContent("\(name) (\(scores.labeled))") {
            Text("\((scores.accuracy ?? 0).formatted(format)) correct · \((scores.calibrationError ?? 0).formatted(format)) ECE")
                .monospacedDigit().help("Expected calibration error in ten confidence ranges. Lower is better.")
        }
    }

    private func resetReport() {
        progress = nil
        output = nil
        notice = nil
    }

    private func select(_ panel: NSSavePanel) async -> URL? {
        let response = if let window = NSApp.keyWindow {
            await panel.beginSheetModal(for: window)
        } else {
            await panel.begin()
        }
        return response == .OK ? panel.url : nil
    }

    private func chooseOutput() {
        guard let input, !picking, !running else { return }
        picking = true
        Task {
            defer { picking = false }
            let panel = NSSavePanel()
            panel.title = "Save New Batch Results"
            panel.message = "Choose a new filename. Each result is saved as it finishes."
            panel.nameFieldStringValue = "Verdict Batch \(UUID().uuidString.prefix(8)).jsonl"
            guard let url = await select(panel) else { return }
            let run = DecisionBatchRun(input: input, output: url, resume: resume, baseline: baseline,
                                       config: supervisor.config, gateway: gateway, questions: questions)
            start(run)
        }
    }

    private func start(_ run: DecisionBatchRun) {
        resetReport()
        task = Task {
            defer { task = nil }
            do {
                try await run.run(isCurrent: {
                    supervisor.state.isReady && supervisor.config == run.config
                }) { update in
                    progress = update
                    output = run.output
                }
                resume = nil
                notice = "Batch complete. Results saved to \(run.output.lastPathComponent)."
            } catch {
                if let output { resume = output }
                if Task.isCancelled {
                    notice = output == nil ? "Canceled before saving." : "Paused. Resume to continue from the last saved row."
                } else if case DecisionsError.server(let status, _) = error {
                    notice = "Server returned HTTP \(status). Check the local server before resuming."
                } else if case DecisionsError.unreachable = error {
                    notice = "Server unavailable. Check the local server before resuming."
                } else {
                    notice = error.localizedDescription
                }
            }
        }
    }
}
