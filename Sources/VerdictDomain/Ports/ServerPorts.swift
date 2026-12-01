import Foundation

public protocol ServerConfigStore: Sendable {
    func loadOrCreate() throws -> ServerConfig
    func save(_ config: ServerConfig) throws
}

public protocol NetworkSecretStore: Sendable {
    func secretLocation(for auth: NetworkAuth) -> URL?
    func readAPIKey() throws -> String
    @discardableResult func ensureAPIKey() throws -> String
    func hasPassword() -> Bool
    func readPassword() throws -> String
    func savePassword(_ password: String) throws
}

public extension NetworkSecretStore {
    func readSecret(for auth: NetworkAuth) throws -> String? {
        switch auth {
        case .none:
            return nil
        case .apiKey:
            return try readAPIKey()
        case .password:
            return try readPassword()
        }
    }
}

public enum InferenceLaunchError: Error, LocalizedError, Equatable, Sendable {
    case executableMissing
    case logUnavailable(String)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .executableMissing: "llama-server is missing from the app bundle"
        case .logUnavailable(let reason): "Could not open log: \(reason)"
        case .launchFailed(let reason): "Could not start server: \(reason)"
        }
    }
}

public protocol ManagedProcess: AnyObject, Sendable {
    var memoryBytes: UInt64? { get }
    func stopSynchronously(gracePeriod: Duration)
    func stop(gracePeriod: Duration) async
}

public struct ServerLaunchResult: Sendable {
    public let process: any ManagedProcess
    public let imagesEnabled: Bool

    public init(process: any ManagedProcess, imagesEnabled: Bool) {
        self.process = process
        self.imagesEnabled = imagesEnabled
    }
}

public protocol InferenceRuntime: Sendable {
    var isExecutableAvailable: Bool { get }
    func hasListener(onLoopbackPort port: Int) -> Bool
    func start(
        config: ServerConfig,
        secretFile: URL?,
        stopGracePeriod: Duration,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> ServerLaunchResult
    func isHealthy(at url: URL) async -> Bool
}

public protocol SystemEnvironment: Sendable {
    var physicalMemoryBytes: UInt64 { get }
    var hostName: String { get }
    var operatingSystemVersionString: String { get }
}
