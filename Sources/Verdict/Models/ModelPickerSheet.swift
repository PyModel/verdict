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
                Text("Download a model from Hugging Face or choose files on this Mac.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DashboardMetrics.inset)

            Divider()

            ModelSetupScrollView(model: model) {
                ModelPickerSections(model: model, chooseFile: chooseFile)
                    .padding(DashboardMetrics.inset)
            }

            Divider()

            footer
                .padding(DashboardMetrics.inset)
        }
        .frame(width: 600, height: 620)
        .background(InitialFocusClearer())
        .onChange(of: model.selectedRelease.id) { fileError = nil }
        .onChange(of: model.hasSwitchedToSelection) { _, switched in
            guard switched else { return }
            model.acknowledgeStart()
            dismiss()
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            if let message = fileError ?? model.selectionError {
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
                OnboardingStatusView(model: model)
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.isBusy {
                    CancelModelSetupButton(model: model)
                    Button("Hide") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    if !model.canStartSelected {
                        CheckModelFilesButton(model: model)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    } else if model.selectedNeedsDownload || !model.selectedServerState.isRunning {
                        if model.selectedNeedsDownload {
                            CheckModelFilesButton(model: model)
                        }
                        Button(primaryTitle, action: model.startSelected)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
    }

    private var primaryTitle: String {
        model.selectedNeedsDownload ? "Download and Use" : model.primaryActionTitle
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
                        CustomModelRow(name: custom, running: model.isServerRunning)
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
        }
    }

    @ViewBuilder
    private func releaseRows(_ releases: [ModelRelease]) -> some View {
        ForEach(releases) { release in
            if release.id != releases.first?.id {
                Divider()
            }
            ModelSetupRow(release: release, model: model)
        }
    }
}

private struct CustomModelRow: View {
    let name: String
    let running: Bool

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
            ConfiguredModelLabel(running: running)
        }
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.vertical, DashboardMetrics.medium)
    }
}
