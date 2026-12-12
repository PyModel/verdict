import Foundation

public struct DecisionImage: Identifiable, Equatable, Sendable {
    public static let limit = 32
    public static let byteLimit = 32 * 1024 * 1024

    public static func fits(_ images: [Self]) -> Bool {
        images.count <= limit && images.reduce(0) { $0 + $1.jpeg.count } <= byteLimit
    }

    public let id = UUID()
    public let name: String
    public let jpeg: Data

    public init(name: String, jpeg: Data) {
        self.name = name
        self.jpeg = jpeg
    }
}
