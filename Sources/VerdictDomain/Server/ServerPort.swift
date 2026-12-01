import Foundation

public enum PortValidationError: Error, LocalizedError, Equatable, Sendable {
    case notANumber
    case outOfRange

    public var errorDescription: String? {
        switch self {
        case .notANumber: "Enter a number from \(ServerPort.allowed.lowerBound) to \(ServerPort.allowed.upperBound)."
        case .outOfRange: "Use a port from \(ServerPort.allowed.lowerBound) to \(ServerPort.allowed.upperBound)."
        }
    }
}

public struct ServerPort: RawRepresentable, Codable, Hashable, Comparable, CustomStringConvertible, Sendable {
    public static let allowed = 1024...65535
    public static let `default` = ServerPort(unchecked: 8012)

    public let rawValue: Int

    public init?(rawValue: Int) {
        guard Self.allowed.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    init(unchecked rawValue: Int) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(Int.self)
        guard let port = ServerPort(rawValue: value) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Port \(value) is outside \(Self.allowed.lowerBound)...\(Self.allowed.upperBound)."
            )
        }
        self = port
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { String(rawValue) }

    public static func < (lhs: ServerPort, rhs: ServerPort) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static func parse(_ text: String) -> Result<ServerPort, PortValidationError> {
        let digits = text.trimmed
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber) else {
            return .failure(.notANumber)
        }
        guard let value = Int(digits) else {
            return .failure(.outOfRange)
        }
        guard let port = ServerPort(rawValue: value) else {
            return .failure(.outOfRange)
        }
        return .success(port)
    }
}
