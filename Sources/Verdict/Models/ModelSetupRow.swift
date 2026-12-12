import SwiftUI
import VerdictApplication
import VerdictDomain

struct ModelSetupScrollView<Content: View>: View {
    let model: ModelOnboardingModel
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content()
            }
            .modifier(ModelCapacityMonitor(model: model))
            .onChange(of: model.selectedRelease.id, initial: true) {
                proxy.scrollTo(model.selectedRelease.id)
            }
            .onChange(of: model.showsToken) {
                if model.showsToken { proxy.scrollTo(model.selectedRelease.id) }
            }
            .onChange(of: model.selectedIsDownloaded) {
                proxy.scrollTo(model.selectedRelease.id)
            }
        }
    }
}

struct ModelSetupRow: View {
    let release: ModelRelease
    let model: ModelOnboardingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingModelRow(release: release, model: model)
            if release.id == model.selectedRelease.id {
                ModelCapacityView(model: model)
                    .padding(.horizontal, DashboardMetrics.large)
                    .padding(.bottom, DashboardMetrics.medium)
                if model.selectedNeedsDownload {
                    OnboardingTokenSection(model: model)
                        .padding(.horizontal, DashboardMetrics.large)
                        .padding(.bottom, DashboardMetrics.medium)
                        .disabled(model.isBusy)
                } else if !model.selectedIsDownloaded {
                    PlaceFilesHint(model: model)
                }
            }
        }
        .id(release.id)
    }
}

struct PlaceFilesHint: View {
    let model: ModelOnboardingModel

    @Environment(\.desktopServices) private var desktop
    @State private var folderError: String?

    var body: some View {
        let release = model.selectedRelease
        let folder = model.folder(for: release)
        let path = (folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            Text("Place both files in this folder, then select Check for Files.")
            Text(release.files.map(\.name).joined(separator: "\n"))
                .monospaced()
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack {
                Label(path, systemImage: "folder")
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Open Folder") {
                    do {
                        try desktop.openFolder(folder)
                        folderError = nil
                    } catch {
                        folderError = error.localizedDescription
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .fixedSize()
            }
            if let folderError {
                Label(folderError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, DashboardMetrics.large)
        .padding(.bottom, DashboardMetrics.medium)
    }
}
