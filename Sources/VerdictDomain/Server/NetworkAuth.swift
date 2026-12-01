public enum NetworkSecretKind: Equatable, Hashable, Sendable {
    case apiKey
    case password
}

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

    public var secretKind: NetworkSecretKind? {
        switch self {
        case .none: nil
        case .apiKey: .apiKey
        case .password: .password
        }
    }
}

public enum NetworkBinding: Equatable, Sendable {
    case loopbackOnly
    case shared(NetworkAuth)

    public var host: String {
        switch self {
        case .loopbackOnly: ServerConfig.loopbackHost
        case .shared: ServerConfig.allInterfacesHost
        }
    }

    public var secretKind: NetworkSecretKind? {
        switch self {
        case .loopbackOnly: nil
        case .shared(let auth): auth.secretKind
        }
    }
}
