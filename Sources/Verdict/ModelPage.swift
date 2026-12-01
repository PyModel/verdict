import SwiftUI
import VerdictCore

struct ModelPage: View {
    let supervisor: ServerSupervisor
    let showOnboarding: () -> Void

    @State private var modelFileSize: Int64?

    private var config: ServerConfig { supervisor.config }

    var body: some View {
        Form {
            Section("Model") {
                LabeledContent("Name", value: config.modelAlias)
                LabeledContent("Quantization", value: config.modelVariant ?? "Unknown")
                LabeledContent("File") {
                    Text(URL(filePath: config.modelPath).lastPathComponent)
                        .font(.callout.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(config.modelPath)
                }
                LabeledContent("File size", value: modelFileSize.map { $0.formatted(.byteCount(style: .file)) } ?? (supervisor.needsModel ? "Not downloaded" : "Unknown"))
                LabeledContent("Vision projector", value: config.mmprojPath.map { URL(filePath: $0).lastPathComponent } ?? "None, text only")
            }
            Section("Runtime") {
                LabeledContent("State", value: supervisor.state.summary)
                LabeledContent("Context size", value: config.contextSize.formatted())
                LabeledContent("Parallel slots", value: config.parallelSlots.formatted())
                LabeledContent("Batch size", value: config.batchSize.formatted())
            }
            Section {
                Button(supervisor.needsModel ? "Download Model…" : "Change Model…", systemImage: "arrow.down.circle", action: showOnboarding)
                Button("Show Model Files in Finder", systemImage: "folder", action: showModelFiles)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Model")
        .task(id: config.modelPath) {
            await loadFileSize()
        }
    }

    private func showModelFiles() {
        ServerActions.showModelFiles(of: supervisor)
    }

    private func loadFileSize() async {
        let path = config.modelPath
        modelFileSize = await Task.detached {
            (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? nil
        }.value
    }
}
