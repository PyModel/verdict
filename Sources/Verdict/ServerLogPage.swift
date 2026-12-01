import SwiftUI
import VerdictCore

struct ServerLogPage: View {
    @State private var lines: [LogLine] = []
    @State private var error: String?
    @State private var search = ""
    @State private var level = LogLevelFilter.all
    @State private var follows = true
    @State private var stamp: LogStamp?

    private var shownLines: [LogLine] {
        lines.filter { line in
            level.includes(line) && (search.isEmpty || line.message.localizedCaseInsensitiveContains(search))
        }
    }

    private var warningCount: Int { lines.count { $0.level == .warning } }
    private var errorCount: Int { lines.count { $0.level == .error } }

    var body: some View {
        let shownLines = shownLines
        VStack(spacing: 0) {
            HStack(spacing: DashboardMetrics.medium) {
                Picker("Level", selection: $level) {
                    Text("All").tag(LogLevelFilter.all)
                    Text("Warnings \(warningCount)").tag(LogLevelFilter.warnings)
                    Text("Errors \(errorCount)").tag(LogLevelFilter.errors)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Toggle("Follow", isOn: $follows)
                    .toggleStyle(.checkbox)
                    .help("Reload every two seconds and keep the newest line in view")
                Button("Copy", systemImage: "doc.on.doc", action: copy)
                    .help("Copy the lines shown")
                Button("Open in Console", systemImage: "arrow.up.forward.app", action: ServerActions.openServerLog)
            }
            .controlSize(.small)
            .padding(.horizontal, DashboardMetrics.large)
            .padding(.vertical, DashboardMetrics.small)
            Divider()
            if let error {
                ContentUnavailableView("No Server Log", systemImage: "doc.text", description: Text(error))
            } else if shownLines.isEmpty && !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else if shownLines.isEmpty {
                ContentUnavailableView(level == .errors ? "No Errors" : "No Warnings", systemImage: "checkmark.circle", description: Text("The last 256 KB of the server log has none."))
            } else {
                ScrollViewReader { proxy in
                    List(shownLines) { line in
                        LogLineRow(line: line)
                    }
                    .listStyle(.inset(alternatesRowBackgrounds: true))
                    .onChange(of: lines) {
                        scrollToEnd(proxy, shownLines)
                    }
                    .onAppear {
                        scrollToEnd(proxy, shownLines)
                    }
                }
            }
        }
        .navigationTitle("Server Log")
        .navigationSubtitle("\(lines.count.formatted()) lines")
        .searchable(text: $search, placement: .toolbar, prompt: "Filter")
        .task(id: follows) {
            await reload(repeating: follows)
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, _ shown: [LogLine]) {
        guard follows, let last = shown.last else { return }
        proxy.scrollTo(last.id, anchor: .bottom)
    }

    private func copy() {
        ServerActions.copy(shownLines.map(\.message).joined(separator: "\n"))
    }

    private func reload(repeating: Bool) async {
        let url = ServerSupervisor.logURL
        repeat {
            let previous = stamp
            do {
                if let update = try await Task.detached(operation: { try LogTail.linesIfChanged(url, since: previous) }).value {
                    stamp = update.stamp
                    lines = update.lines
                }
                error = nil
            } catch {
                stamp = nil
                self.error = "Verdict has not written \(url.path(percentEncoded: false)) yet."
            }
            guard repeating else { return }
            try? await Task.sleep(for: .seconds(2))
        } while !Task.isCancelled
    }
}
