import Foundation
import ImageIO
import UniformTypeIdentifiers
import VerdictDomain

public enum DecisionImageImporter {
    public enum ImportError: LocalizedError {
        case invalid, tooLarge

        public var errorDescription: String? {
            switch self {
            case .invalid: "Choose a readable PNG or JPEG image."
            case .tooLarge: "Choose an image smaller than 12 MB and no larger than 40 megapixels."
            }
        }
    }

    @concurrent
    public static func load(_ url: URL) async throws -> DecisionImage {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let byteLimit = 12 * 1024 * 1024
        let metadata = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard url.isFileURL, metadata.isRegularFile == true else { throw ImportError.invalid }
        guard let size = metadata.fileSize, size <= byteLimit else { throw ImportError.tooLarge }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: byteLimit + 1) else { throw ImportError.invalid }
        guard data.count <= byteLimit else { throw ImportError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?, [UTType.png.identifier, UTType.jpeg.identifier].contains(type),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0 else { throw ImportError.invalid }
        guard width <= 40_000_000 / height else { throw ImportError.tooLarge }
        try Task.checkCancellation()
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1536,
        ]
        let bytes = NSMutableData()
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw ImportError.invalid }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ImportError.invalid }
        return DecisionImage(name: url.lastPathComponent, jpeg: bytes as Data)
    }
}
