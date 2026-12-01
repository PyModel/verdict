import SwiftUI
import VerdictApplication
import VerdictDomain

struct ServerLogPage: View {
    @Bindable var model: ServerLogModel
    @Environment(\.desktopServices) private var desktop

    var body: some View {
        let shownLines = model.shownLines
        VStack(spacing: 0) {
            HStack(spacing: DashboardMetrics.medium) {
                Picker("Level", selection: $model.level) {
                    Text("All").tag(LogLevelFilter.all)
                    Text("Warnings \(model.warningCount)").tag(LogLevelFilter.warnings)
                    Text("Errors \(model.errorCount)").tag(LogLevelFilter.errors)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Toggle("Follow", isOn: $model.follows)
                    .toggleStyle(.checkbox)
                    .help("Reload every two seconds and keep the newest line in view")
                Button("Copy", systemImage: "doc.on.doc", action: copy)
                    .help("Copy the lines shown")
                Button("Open in Console", systemImage: "arrow.up.forward.app", action: desktop.openServerLog)
            }
            .controlSize(.small)
            .padding(.horizontal, DashboardMetrics.large)
            .padding(.vertical, DashboardMetrics.small)
            Divider()
            switch model.state {
            case .unavailable(let message):
                ContentUnavailableView("No Server Log", systemImage: "doc.text", description: Text(message))
            case .loaded:
                if shownLines.isEmpty && !model.search.isEmpty {
                    ContentUnavailableView.search(text: model.search)
                } else if shownLines.isEmpty {
                    ContentUnavailableView(emptyTitle, systemImage: "checkmark.circle", description: Text("The last \(Int64(model.byteLimit).formatted(.byteCount(style: .file))) of the server log has none."))
                } else {
                    ScrollViewReader { proxy in
                        List(shownLines) { line in
                            LogLineRow(line: line)
                        }
                        .listStyle(.inset(alternatesRowBackgrounds: true))
                        .onChange(of: model.lines) {
                            scrollToEnd(proxy, shownLines)
                        }
                        .onAppear {
                            scrollToEnd(proxy, shownLines)
                        }
                    }
                }
            }
        }
        .navigationTitle("Server Log")
        .navigationSubtitle("\(model.lines.count.formatted()) lines")
        .searchable(text: $model.search, placement: .toolbar, prompt: "Filter")
        .task(id: model.follows) {
            await model.reload(repeating: model.follows)
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, _ shown: [LogLine]) {
        guard model.follows, let last = shown.last else { return }
        proxy.scrollTo(last.id, anchor: .bottom)
    }

    private func copy() {
        desktop.copyToClipboard(model.visibleLogText())
    }

    private var emptyTitle: LocalizedStringKey {
        switch model.level {
        case .all: "No Log Lines"
        case .warnings: "No Warnings"
        case .errors: "No Errors"
        }
    }
}
