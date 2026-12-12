import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import VerdictDomain
import VerdictInfrastructure

struct DecisionImagesField: View {
    @Binding var images: [DecisionImage]
    @Binding var selection: [URL]
    @Binding var text: String
    let supportsImages: Bool
    let tokensPerRequest: Int

    @State private var readImages = false

    @State private var choosing = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
            HStack {
                Label("Files", systemImage: "paperclip").font(.subheadline.bold())
                Spacer()
                if !selection.isEmpty {
                    ProgressView().controlSize(.small)
                    Button("Cancel Import") { selection = [] }
                } else {
                    Menu("Import") {
                        Button("Add Files…") { readImages = false; choosing = true }
                        Button("Read Text from Images…") { readImages = true; choosing = true }
                    }
                    .fixedSize()
                }
            }
            Text(supportsImages ? "Drop text files, PDFs, PNGs or JPEGs here." : "Drop text files or PDFs here. Use Read Text for images.")
                .font(.caption).foregroundStyle(.secondary)
            Text("\(images.count) of \(DecisionImage.limit) images · \(tokensPerRequest.formatted()) tokens per request")
                .font(.caption).foregroundStyle(.secondary)
            if text.utf8.count / 4 + images.count * 1024 >= tokensPerRequest {
                Label("This input may exceed the context. Try fewer images or a shorter text.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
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
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard selection.isEmpty, !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
            readImages = false
            selection = urls
            return true
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: readImages ? [.png, .jpeg] : [.png, .jpeg, .pdf, .plainText],
                      allowsMultipleSelection: true) { result in
            do {
                selection = try result.get()
            } catch let failure as CocoaError where failure.code == .userCancelled {
                return
            } catch let failure {
                error = failure.localizedDescription
            }
        }
        .onDisappear { selection = [] }
        .task(id: selection) {
            let files = selection
            guard !files.isEmpty else { return }
            error = nil
            do {
                let loaded = try await DecisionDocumentImporter.load(files, readImages: readImages,
                                                                     supportsImages: supportsImages, existing: images)
                try Task.checkCancellation()
                guard selection == files else { return }
                guard DecisionImage.fits(images + loaded.images) else { throw DecisionDocumentImporter.Failure.imageLimit }
                if !loaded.text.isEmpty {
                    let combined = VerificationDraft.appending(loaded.text, to: text)
                    guard combined.utf8.count <= DecisionDocumentImporter.textLimit else { throw DecisionDocumentImporter.Failure.tooLarge }
                    text = combined
                }
                images += loaded.images
            } catch {
                guard !Task.isCancelled, selection == files else { return }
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
        .task(id: image.id) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 96,
            ]
            if let source = CGImageSourceCreateWithData(image.jpeg as CFData, nil),
               let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                preview = NSImage(cgImage: thumbnail, size: .zero)
            }
        }
    }
}
