import Foundation

public struct DecisionEndpoint: Equatable, Sendable {
    public let url: URL
    public let bearerToken: String?

    public init(url: URL, bearerToken: String? = nil) {
        self.url = url
        self.bearerToken = bearerToken
    }
}

public protocol DecisionsGateway: Sendable {
    func send(_ request: DecisionRequest) async throws -> DecisionResponse
}

public protocol DecisionsTransport: Sendable {
    func send(_ request: DecisionRequest, to endpoint: DecisionEndpoint) async throws -> DecisionResponse
}
