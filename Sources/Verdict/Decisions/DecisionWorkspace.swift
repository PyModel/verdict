import SwiftUI
import VerdictApplication
import VerdictDomain

struct DecisionWorkspace: View {
    let supervisor: ServerSupervisor
    @Bindable var model: DashboardModel
    var quick: QuickDecision?

    private static let inputMinimum: CGFloat = 340
    private static let outputMinimum: CGFloat = 300

    private enum Pane { case input, output }
    @State private var pane = Pane.input
    @State private var selectedFiles: [URL] = []
    @State private var showsRaw = false

    private var mode: VerificationMode { model.mode }
    private var run: RunState { model.run(for: mode) }

    var body: some View {
        GeometryReader { space in
            if space.size.width >= Self.inputMinimum + 1 + Self.outputMinimum {
                HSplitView {
                    input.frame(minWidth: Self.inputMinimum, idealWidth: 520, maxWidth: .infinity)
                    output.frame(minWidth: Self.outputMinimum, idealWidth: 400, maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    Picker("Workspace pane", selection: $pane) {
                        Text("Input").tag(Pane.input)
                        Text("Output").tag(Pane.output)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(DashboardMetrics.medium)
                    Divider()
                    switch pane {
                    case .input: input
                    case .output: output
                    }
                }
            }
        }
        .onChange(of: showsRaw) { pane = .output }
        .onChange(of: quick?.importID) { pane = .input }
        .disabled(quick?.isImporting == true)
        .overlay {
            if let quick, quick.isImporting {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Preparing files…")
                    Button("Cancel", action: quick.cancelImport)
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .navigationTitle(mode.title)
        .navigationSubtitle(mode.summary)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                DecisionToolsMenu(supervisor: supervisor, model: model, isImporting: !selectedFiles.isEmpty || quick?.isImporting == true)
            }
            .standalone()
            ToolbarItem(placement: .primaryAction) {
                Button("Request Details", systemImage: "curlybraces") {
                    showsRaw.toggle()
                    pane = .output
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .help("Toggle the raw response and request details (⌥⌘I)")
            }
            .standalone()
        }
    }

    private var input: some View {
        RequestColumn(mode: mode, draft: $model[draft: mode], selectedFiles: $selectedFiles,
                      serverReady: supervisor.state.isReady,
                      supportsImages: supervisor.supportsImages, tokensPerRequest: supervisor.config.runtimeSizes.tokensPerRequest,
                      canRun: model.canRun(mode), isRunning: run.isRunning) {
            guard supervisor.state.isReady, model.draft(for: mode).images.isEmpty || supervisor.supportsImages,
                  model.start(mode) != nil else { return }
            showsRaw = false
            pane = .output
        } cancel: {
            model.cancel(mode)
        }
    }

    private var output: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Output format", selection: $showsRaw) {
                Text("Result").tag(false)
                Text("Raw Response").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(DashboardMetrics.medium)
            Divider()
            if showsRaw {
                RequestInspector(mode: mode, draft: model.draft(for: mode), endpoint: supervisor.config.decisionsURL, run: run)
            } else {
                ResultColumn(mode: mode, run: run, isStale: model.isStale(mode)) { showsRaw = true }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary)
    }
}
