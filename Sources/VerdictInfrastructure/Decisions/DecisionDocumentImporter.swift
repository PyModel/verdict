import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import VerdictDomain
import Vision

public enum DecisionDocumentImporter {
    public enum Failure: LocalizedError {
        case unsupported, unreadable, tooManyFiles, locked, tooManyPages, tooLarge, noText, imageLimit, noProjector

        public var errorDescription: String? {
            switch self {
            case .unsupported: "Choose a text file, PDF, PNG or JPEG."
            case .unreadable: "The file could not be read. Check its format and permissions."
            case .locked: "Unlock the PDF before importing it."
            case .tooManyFiles: "Select up to 32 files at once."
            case .tooManyPages: "Import up to 50 pages per PDF."
            case .tooLarge: "Use files under 25 MB and up to 1 MB of extracted text in total."
            case .noText: "No text was found. Try a clearer scan or attach the image directly."
            case .imageLimit: "Use up to 32 images and 32 MB of prepared images per request."
            case .noProjector: "Load a vision projector or choose Read Text to extract the words."
            }
        }
    }

    public struct Imported: Sendable {
        public var text = ""
        public var images: [DecisionImage] = []
    }

    @concurrent
    public static func load(_ urls: [URL], readImages: Bool, supportsImages: Bool, existing: [DecisionImage]) async throws -> Imported {
        guard !urls.isEmpty else { throw Failure.noText }
        guard urls.count <= 32 else { throw Failure.tooManyFiles }
        var result = Imported()
        for url in urls {
            try Task.checkCancellation()
            guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { throw Failure.unsupported }
            let text: String
            if type.conforms(to: .image) {
                guard readImages || supportsImages else { throw Failure.noProjector }
                let image = try await DecisionImageImporter.load(url)
                if !readImages {
                    result.images.append(image)
                    guard DecisionImage.fits(existing + result.images) else { throw Failure.imageLimit }
                    continue
                }
                guard let source = CGImageSourceCreateWithData(image.jpeg as CFData, nil),
                      let bitmap = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.unreadable }
                text = try recognize(bitmap)
            } else {
                guard type.conforms(to: .text) || type.conforms(to: .pdf) else { throw Failure.unsupported }
                text = try extract(url, pdf: type.conforms(to: .pdf))
            }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.noText }
            result.text = VerificationDraft.appending(text, to: result.text)
            guard result.text.utf8.count <= textLimit else { throw Failure.tooLarge }
        }
        try Task.checkCancellation()
        return result
    }

    public static let textLimit = 1_048_576

    private static func extract(_ url: URL, pdf: Bool) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let limit = pdf ? 25 * 1024 * 1024 : textLimit
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw Failure.unsupported }
        guard let size = values.fileSize, size <= limit else { throw Failure.tooLarge }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), !data.isEmpty else { throw Failure.noText }
        guard data.count <= limit else { throw Failure.tooLarge }
        if !pdf {
            guard let text = String(data: data, encoding: .utf8), !text.contains("\0") else { throw Failure.unreadable }
            return text
        }
        guard let document = PDFDocument(data: data) else { throw Failure.unreadable }
        guard !document.isLocked else { throw Failure.locked }
        guard document.pageCount <= 50 else { throw Failure.tooManyPages }
        var text = ""
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            let pageText: String = try autoreleasepool {
                guard let page = document.page(at: index) else { throw Failure.unreadable }
                if let content = page.string, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return content
                }
                let size = page.bounds(for: .mediaBox).size
                guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { throw Failure.unreadable }
                let scale = 1800 / max(size.width, size.height)
                let preview = page.thumbnail(of: CGSize(width: size.width * scale, height: size.height * scale), for: .mediaBox)
                guard let image = preview.cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw Failure.unreadable }
                return try recognize(image)
            }
            text = VerificationDraft.appending(pageText, to: text)
            guard text.utf8.count <= textLimit else { throw Failure.tooLarge }
        }
        return text
    }

    private static func recognize(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
