import SwiftUI
import VerdictCore

struct ServerLogPage: View {
    @State private var text = ""
    @State private var error: String?
    @State private var filter = ""
    @State private var follows = true

    private var shownText: String {
        guard !filter.isEmpty else { return text }
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.localizedCaseInsensitiveContains(filter) }
            .joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DashboardMetrics.medium) {
                TextField("Filter", text: $filter, prompt: Text("Filter lines"))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                Toggle("Follow", isOn: $follows)
                    .toggleStyle(.checkbox)
                    .help("Reload the log every two seconds")
                Spacer()
                Button("Copy", systemImage: "doc.on.doc", action: copy)
                Button("Open in Console", systemImage: "arrow.up.forward.app", action: ServerActions.openServerLog)
            }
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
