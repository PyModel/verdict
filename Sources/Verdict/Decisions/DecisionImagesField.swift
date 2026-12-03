import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VerdictDomain
import VerdictInfrastructure

struct DecisionImagesField: View {
    @Binding var images: [DecisionImage]
    @Binding var selection: [URL]
    let supportsImages: Bool

    @State private var choosing = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            HStack {
                Label("Images", systemImage: "photo.on.rectangle").font(.subheadline.bold())
                Spacer()
                if !selection.isEmpty { ProgressView().controlSize(.small) }
                Button("Add images…") { choosing = true }
                    .disabled(!supportsImages || images.count >= DecisionImage.limit || !selection.isEmpty)
            }
            Text(supportsImages
                 ? "Attach PNG or JPEG evidence alongside text, or use an image instead of content or evidence."
                 : "Load a vision projector to send images.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(images) { image in
                HStack {
                    AttachmentThumbnail(image: image)
                    Text(image.name).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button {
                        images.removeAll { $0.id == image.id }
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(image.name)")
                }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.png, .jpeg], allowsMultipleSelection: true) { result in
            do {
                let urls = try result.get()
                error = nil
                guard urls.count <= DecisionImage.limit - images.count else {
                    error = "Attach up to \(DecisionImage.limit) images per request."
                    return
                }
                selection = urls
            } catch let failure as CocoaError where failure.code == .userCancelled {
                return
            } catch let failure {
                error = failure.localizedDescription
            }
        }
        .task(id: selection) {
            guard !selection.isEmpty else { return }
            do {
                var loaded: [DecisionImage] = []
                for url in selection {
                    loaded.append(try await DecisionImageImporter.load(url))
                }
                try Task.checkCancellation()
                images += loaded
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
            selection = []
        }
    }
}

private struct AttachmentThumbnail: View {
    let image: DecisionImage
    @State private var preview: NSImage?

    var body: some View {
        Group {
            if let preview {
                Image(nsImage: preview).resizable().scaledToFit()
            } else {
                Image(systemName: "photo")
            }
        }
        .frame(width: 48, height: 36)
        .accessibilityHidden(true)
        .task(id: image.id) { preview = NSImage(data: image.jpeg) }
    }
}
