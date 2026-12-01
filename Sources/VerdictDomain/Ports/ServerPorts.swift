import Foundation

public protocol ServerConfigStore: Sendable {
    func loadOrCreate() throws -> ServerConfig
    func save(_ config: ServerConfig) throws
}

public protocol NetworkSecretStore: Sendable {
    func prepareLaunchSecret(_ kind: NetworkSecretKind) throws -> URL
    func readSecret(_ kind: NetworkSecretKind) throws -> NetworkSecret
    func hasPassword() -> Bool
    func savePassword(_ password: NetworkPassword) throws
}

public enum InferenceLaunchError: Error, LocalizedError, Equatable, Sendable {
    case executableMissing
    case portInUse(ServerPort)
    case missingNetworkSecret
    case logUnavailable(String)
    case launchFailed(String)
    case pidUnrecorded(String)

    public var errorDescription: String? {
        switch self {
        case .executableMissing: "llama-server is missing from the app bundle"
        case .portInUse(let port): "Port \(port) is in use"
        case .missingNetworkSecret: "Network access needs a sign-in secret before the server can start"
        case .logUnavailable(let reason): "Could not open log: \(reason)"
        case .launchFailed(let reason): "Could not start server: \(reason)"
        case .pidUnrecorded(let reason): "Could not record the server process: \(reason)"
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
    func hasListener(onLoopbackPort port: ServerPort) -> Bool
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
