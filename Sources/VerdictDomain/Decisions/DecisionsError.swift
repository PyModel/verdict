import Foundation

public enum DecisionsError: LocalizedError, Equatable {
    case invalidResponse(String)
    case unauthorized
    case missingSecret
    case server(status: Int, message: String)
    case tooLarge
    case timedOut
    case inputTooLong(tokens: Int, limit: Int)
    case unreachable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse(let reason): "Invalid response. \(reason)"
        case .unauthorized: "The server refused the request: the API key or password does not match."
        case .missingSecret: "Network sign-in is on, but its key or password file is missing."
        case .server(let status, let message): "The server answered HTTP \(status). \(message)"
        case .tooLarge: "The reply is larger than 1 MB, so it was not read."
        case .timedOut: "The request timed out."
        case .inputTooLong(let tokens, let limit):
            "The input is \(tokens.formatted()) tokens, but the server reads at most \(limit.formatted()) per request. Shorten the input, or raise contextSize and batchSize in config.json."
        case .unreachable(let reason): "The server could not be reached. \(reason)"
        }
    }
}
