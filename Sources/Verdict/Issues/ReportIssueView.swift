import SwiftUI
import VerdictApplication
import VerdictDomain

struct ReportIssueView: View {
    static let windowID = "report-issue"
    @Bindable var reporter: IssueReporter
    let supervisor: ServerSupervisor

    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openURL) private var openURL
    @State private var title = ""
    @State private var details = ""
    @State private var includesDetails = true
    @State private var sending = false
    @State private var status: String?

    private var crash: CrashReport? {
        reporter.kind == .crash ? reporter.crashes.first : nil
    }

    private var report: IssueReport {
        IssueReport(
            category: IssueCategory(kind: reporter.kind, crash: crash),
            title: title,
            details: details,
            diagnostics: includesDetails ? supervisor.diagnosticSummary(appVersion: AppBuild.versionLine) : nil
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                if let crash {
                    CrashNotice(crash: crash)
                }
                Section {
                    Picker("Type", selection: $reporter.kind) {
                        ForEach(IssueKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("Title", text: $title, prompt: Text("A short summary"))
                    TextField("Details", text: $details, prompt: Text(reporter.kind.detailsPrompt), axis: .vertical)
                        .lineLimit(4...10)
                }
                Section {
                    Toggle("Include system and server details", isOn: $includesDetails)
                    DisclosureGroup("Preview") {
                        Text(report.body)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } header: {
                    Text("Included in the report")
                } footer: {
                    Text("Open in GitHub shows the issue before anything is posted. No file paths, prompts or API keys are included.")
                        .foregroundStyle(.secondary)
                }
                if reporter.kind == .crash {
                    Section {
                        Toggle("Send crash reports automatically", isOn: $reporter.sendsCrashReports)
                    } footer: {
                        Text("Sends only the crash summary shown above to verdict.pymodel.com, which files it on GitHub.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            ReportActions(
                status: status,
                canSend: crash != nil && !sending,
                canOpen: !sending && (!title.trimmingCharacters(in: .whitespaces).isEmpty || crash != nil),
                cancel: close,
                send: sendCrash,
                open: openOnGitHub
            )
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .background(InitialFocusClearer(onClose: reporter.markCrashesSeen))
        .onAppear(perform: prefill)
        .onChange(of: reporter.kind, prefill)
        .onChange(of: crash?.fileName) {
            title = ""
            prefillTitle()
        }
    }

    private func prefill() {
        status = nil
        prefillTitle()
    }

    private func prefillTitle() {
        guard let crash, title.isEmpty else { return }
        title = "\(crash.process) quit with \(crash.exception.components(separatedBy: " · ").first ?? "a crash")"
    }

    private func close() {
        dismissWindow(id: ReportIssueView.windowID)
    }

    private func openOnGitHub() {
        openURL(report.newIssueURL(repository: AppBuild.repositoryURL))
        if let crash {
            reporter.markHandled(crash)
        }
        if crash == nil {
            close()
        }
    }

    private func sendCrash() {
        guard let crash else { return }
        sending = true
        status = "Sending…"
        Task {
            do {
                let issue = try await reporter.send(crash)
                status = issue == nil ? "Sent. Thank you." : "Sent. Opening the issue…"
                if let issue { openURL(issue) }
            } catch {
                status = "Couldn't send: \(error.localizedDescription) Use Open in GitHub instead."
            }
            sending = false
        }
    }
}

extension OpenWindowAction {
    func reportBug(with reporter: IssueReporter) {
        reporter.kind = .bug
        self(id: ReportIssueView.windowID)
    }
}
