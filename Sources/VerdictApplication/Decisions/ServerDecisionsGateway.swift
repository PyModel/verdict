import Foundation
import VerdictDomain

public struct ServerDecisionsGateway: DecisionsGateway {
    private let resolveConfig: @Sendable () async -> ServerConfig
    private let secretStore: any NetworkSecretStore
    private let transport: any DecisionsTransport

    public init(
        resolveConfig: @escaping @Sendable () async -> ServerConfig,
        secretStore: any NetworkSecretStore,
        transport: any DecisionsTransport
    ) {
        self.resolveConfig = resolveConfig
        self.secretStore = secretStore
        self.transport = transport
    }

    public func send(_ request: DecisionRequest) async throws -> DecisionResponse {
        let config = await resolveConfig()
        let token: NetworkSecret?
        do {
            token = try config.networkBinding.secretKind.map(secretStore.readSecret)
        } catch NetworkSecretError.missing, NetworkSecretError.passwordNotSet {
            throw DecisionsError.missingSecret
        }
        return try await transport.send(request, to: DecisionEndpoint(url: config.decisionsURL, bearerToken: token))
    }
}
