public enum PortInput: Equatable, Sendable {
    case valid(Int)
    case invalid(String)

    public static let allowed = 1024...65535

    public init(_ text: String) {
        let digits = text.trimmed
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber), let port = Int(digits) else {
            self = .invalid("Enter a number from \(Self.allowed.lowerBound) to \(Self.allowed.upperBound).")
            return
        }
        guard Self.allowed.contains(port) else {
            self = .invalid("Use a port from \(Self.allowed.lowerBound) to \(Self.allowed.upperBound).")
            return
        }
        self = .valid(port)
    }
}
