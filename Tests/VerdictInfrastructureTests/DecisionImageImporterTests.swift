import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import VerdictInfrastructure

struct DecisionImageImporterTests {
    @Test func convertsPNGToBoundedJPEGAndRejectsMislabeledText() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let context = try #require(CGContext(data: nil, width: 2048, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let source = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, source, nil)
        try #require(CGImageDestinationFinalize(output))
        let image = try await DecisionImageImporter.load(url)
        let jpeg = try #require(CGImageSourceCreateWithData(image.jpeg as CFData, nil))
        #expect(CGImageSourceGetType(jpeg) as String? == UTType.jpeg.identifier)
        let decoded = try #require(CGImageSourceCreateImageAtIndex(jpeg, 0, nil))
        #expect(decoded.width == 1536 && decoded.height == 48)

        try Data("not an image".utf8).write(to: url)
        await #expect(throws: DecisionImageImporter.ImportError.invalid) { try await DecisionImageImporter.load(url) }
    }
}
