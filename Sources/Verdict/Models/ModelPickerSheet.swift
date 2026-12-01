import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelPickerSheet: View {
    @Bindable var model: ModelOnboardingModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.desktopServices) private var desktop
    @State private var fileError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
                Text("Change Model")
                    .font(.title2.bold())
                Text("Use a model already on this Mac, download one from Hugging Face, or choose a GGUF file.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DashboardMetrics.inset)

            Divider()

            ScrollView {
                ModelPickerSections(model: model, chooseFile: chooseFile)
                    .padding(DashboardMetrics.inset)
            }

            Divider()

            footer
                .padding(DashboardMetrics.inset)
        }
        .frame(width: 600, height: 620)
        .onChange(of: model.hasSwitchedToSelection) { _, switched in
            guard switched else { return }
            model.acknowledgeStart()
            dismiss()
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if let message = fileError ?? model.tokenError ?? model.configError {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if model.selectedFit == .insufficient {
                Label(
                    "\(model.selectedRelease.name) needs at least \(model.selectedRelease.minimumMemoryLabel) of memory. This Mac has \(model.physicalMemoryBytes.formatted(.byteCount(style: .memory))).",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .center, spacing: DashboardMetrics.medium) {
                OnboardingStatusView(phase: model.selectedPhase, serverState: model.selectedServerState, isDownloaded: model.selectedIsDownloaded)
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.isBusy {
                    Button("Cancel Download", role: .cancel, action: model.cancelDownload)
                    Button("Hide") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    if model.rowStatus(for: model.selectedRelease) != .inUse {
                        Button(primaryTitle, action: model.startSelected)
                            .keyboardShortcut(.defaultAction)
                            .disabled(!model.canStartSelected)
                    }
                }
            }
        }
    }

    private var primaryTitle: String {
        model.selectedNeedsDownload ? "Download and Use" : "Use \(model.selectedRelease.shortName)"
    }

    private func chooseFile() {
        guard let url = desktop.chooseLocalModelURL() else { return }
        do {
            fileError = nil
            if try model.useLocalFile(at: url) {
                dismiss()
            }
        } catch {
            fileError = error.localizedDescription
        }
    }
}

struct ModelPickerSections: View {
    @Bindable var model: ModelOnboardingModel
    let chooseFile: () -> Void

    private var onDisk: [ModelRelease] { model.releases(in: [.inUse, .onDisk]) }
    private var downloadable: [ModelRelease] { model.releases(in: [.notDownloaded]) }
    private var placedByHand: [ModelRelease] { model.releases(in: [.localOnly]) }

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.inset) {
            if !onDisk.isEmpty || model.customModelName != nil {
                ControlCard("On this Mac") {
                    if let custom = model.customModelName {
                        CustomModelRow(name: custom)
                        if !onDisk.isEmpty { Divider() }
                    }
                    releaseRows(onDisk)
                }
            }
            if !downloadable.isEmpty {
                ControlCard("Download from Hugging Face") {
                    releaseRows(downloadable)
                }
            }
            ControlCard("From a folder or file") {
                if !placedByHand.isEmpty {
                    releaseRows(placedByHand)
                    Divider()
                }
                ControlRow("GGUF file", detail: "A vision projector (mmproj) in the same folder is attached automatically") {
                    Button("Choose File…", systemImage: "doc.badge.plus", action: chooseFile)
                        .disabled(model.isBusy)
                }
            }
            if model.selectedNeedsDownload {
                DisclosureGroup(isExpanded: $model.showsToken) {
                    OnboardingTokenSection(model: model)
                        .padding(.top, DashboardMetrics.small)
                } label: {
                    Text(model.hasSavedToken ? "Hugging Face token (saved)" : "Hugging Face token (optional)")
                }
            }
        }
    }

    @ViewBuilder
    private func releaseRows(_ releases: [ModelRelease]) -> some View {
        ForEach(releases) { release in
            if release.id != releases.first?.id {
                Divider()
            }
            OnboardingModelRow(release: release, model: model)
            if model.rowStatus(for: release) == .localOnly, release.id == model.selectedRelease.id {
                PlaceFilesHint(folder: model.folder(for: release))
            }
        }
    }

}

private struct CustomModelRow: View {
    let name: String

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Image(systemName: "largecircle.fill.circle")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                Text("GGUF file chosen from disk")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Label("In use", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }
}

private struct PlaceFilesHint: View {
    let folder: URL

    @Environment(\.desktopServices) private var desktop

    var body: some View {
        HStack(spacing: DashboardMetrics.medium) {
            Text("This model is not hosted for download. Put its GGUF files in \((folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DashboardMetrics.medium)
            Button("Open Folder") { desktop.openFolder(folder) }
                .fixedSize()
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.bottom, DashboardMetrics.medium)
    }
}
