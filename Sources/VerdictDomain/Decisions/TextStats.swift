public struct TextStats: Equatable, Sendable {
    public let lines: Int
    public let characters: Int

    public static let empty = TextStats(lines: 0, characters: 0)

    public init(lines: Int, characters: Int) {
        self.lines = lines
        self.characters = characters
    }

    public init(counting text: String) {
        lines = text.isEmpty ? 0 : text.utf8.count { $0 == 0x0A } + 1
        characters = text.count
    }

    public var summary: String {
        "\(lines.formatted()) lines · \(characters.formatted()) characters"
    }
}
