public enum NetworkAuth: String, Codable, CaseIterable, Sendable {
    case none
    case apiKey
    case password

    public var title: String {
        switch self {
        case .apiKey: "API Key"
        case .password: "Password"
        case .none: "None"
        }
    }
}
