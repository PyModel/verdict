import SwiftUI
import VerdictCore

struct ServerLogPage: View {
    @State private var lines: [LogLine] = []
    @State private var error: String?
    @State private var search = ""
    @State private var level = LogLevelFilter.all
    @State private var follows = true

    private var shownLines: [LogLine] {
        lines.filter { line in
            level.includes(line) && (search.isEmpty || line.message.localizedCaseInsensitiveContains(search))
        }
    }

    private var warningCount: Int { lines.count { $0.level == .warning } }
    private var errorCount: Int { lines.count { $0.level == .error } }

    var body: some View {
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
            } else {
                ScrollViewReader { proxy in
                    ScrollView([.vertical, .horizontal]) {
                        Text(shownText)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(DashboardMetrics.medium)
                        Color.clear
                            .frame(height: 1)
                            .id("end")
                    }
                    .onChange(of: text) {
                        if follows { proxy.scrollTo("end", anchor: .bottom) }
                    }
                }
            }
        }
        .navigationTitle("Server Log")
        .task(id: follows) {
            await reload(repeating: follows)
        }
    }

    private func copy() {
        ServerActions.copy(shownText)
    }

    private func reload(repeating: Bool) async {
        repeat {
            do {
                text = try await LogTail.read(ServerSupervisor.logURL)
                error = nil
            } catch {
                self.error = "Verdict has not written \(ServerSupervisor.logURL.path(percentEncoded: false)) yet."
            }
            guard repeating else { return }
            try? await Task.sleep(for: .seconds(2))
        } while !Task.isCancelled
    }
}
