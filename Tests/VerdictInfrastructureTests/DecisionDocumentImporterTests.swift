import AppKit
import CoreText
import Testing
import VerdictDomain
import VerdictInfrastructure

struct DecisionDocumentImporterTests {
    private func temporaryFile(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(ext)
    }

    private func load(_ urls: [URL]) async throws -> DecisionDocumentImporter.Imported {
        try await DecisionDocumentImporter.load(urls, readImages: false, supportsImages: false, existing: [])
    }

    @Test func importsTextAndSearchablePDFInOrderWithoutVisionProjector() async throws {
        let txt = temporaryFile("txt")
        let pdf = temporaryFile("pdf")
        defer {
            try? FileManager.default.removeItem(at: txt)
            try? FileManager.default.removeItem(at: pdf)
        }
        try "First sample".write(to: txt, atomically: true, encoding: .utf8)
        var rect = CGRect(x: 0, y: 0, width: 500, height: 100)
        let context = try #require(CGContext(pdf as CFURL, mediaBox: &rect, nil))
        context.beginPDFPage(nil)
        context.textPosition = CGPoint(x: 10, y: 40)
        let text = NSAttributedString(string: "Second sample", attributes: [.font: NSFont.systemFont(ofSize: 26)])
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        context.endPDFPage()
        context.closePDF()
        let imported = try await load([txt, pdf])
        #expect(imported.images.isEmpty)
        #expect(imported.text.hasPrefix("First sample"))
        #expect(imported.text.contains("Second sample"))
    }

    @Test func invalidFilesAndOversizeAggregatesFailBeforeImport() async throws {
        typealias Failure = DecisionDocumentImporter.Failure
        let url = temporaryFile("txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data([0xff]).write(to: url)
        await #expect(throws: Failure.unreadable) { try await load([url]) }
        try Data(repeating: 65, count: 524_289).write(to: url)
        await #expect(throws: Failure.tooLarge) { try await load([url, url]) }
        do {
            _ = try await load(Array(repeating: url, count: 33))
            Issue.record("An oversized selection must fail")
        } catch {
            #expect(error.localizedDescription == "Select up to 32 files at once.")
        }
        await #expect(throws: Failure.noProjector) { try await load([temporaryFile("png")]) }
        await #expect(throws: Failure.unsupported) { try await load([temporaryFile("mp3")]) }
    }
}
