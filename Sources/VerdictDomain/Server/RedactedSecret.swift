public protocol RedactedSecret: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable, Sendable {
    var rawValue: String { get }
}

public extension RedactedSecret {
    var description: String { "<redacted>" }
    var debugDescription: String { "<redacted>" }
    var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }
}

public struct NetworkSecret: RedactedSecret, Equatable, Hashable {
    public let rawValue: String

    public init?(_ raw: String) {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty else { return nil }
        self.rawValue = trimmed
    }
}
