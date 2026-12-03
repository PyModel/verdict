import Foundation

public struct DecisionImage: Identifiable, Equatable, Sendable {
    public static let limit = 4
    public let id = UUID()
    public let name: String
    public let jpeg: Data

    public init(name: String, jpeg: Data) {
        self.name = name
        self.jpeg = jpeg
    }
}
