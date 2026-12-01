public enum PortInput: Equatable, Sendable {
    case valid(ServerPort)
    case invalid(String)

    public static var allowed: ClosedRange<Int> { ServerPort.allowed }

    public init(_ text: String) {
        switch ServerPort.parse(text) {
        case .success(let port):
            self = .valid(port)
        case .failure(let error):
            self = .invalid(error.localizedDescription)
        }
    }
}
