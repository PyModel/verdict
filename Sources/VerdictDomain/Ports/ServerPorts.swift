import Foundation

public protocol ServerConfigStore: Sendable {
    func load() throws -> StoredServerConfig
    func save(_ config: ServerConfig) throws
    func save(_ config: ServerConfig, replacing expected: ServerConfig) throws -> Bool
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
    func hasLeftoverServer() -> Bool
    func reclaimLeftoverServer(gracePeriod: Duration) async
    func start(
        config: ServerConfig,
        secretFile: URL?,
        stopGracePeriod: Duration,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> ServerLaunchResult
    func health(at url: URL) async -> ServerHealth
}

public enum InferenceExitStatus {
    public static let startupOutOfMemory: Int32 = 75
    public static let computeFailed: Int32 = 76
}

public protocol SystemEnvironment: Sendable {
    var physicalMemoryBytes: UInt64 { get }
    var hostName: String { get }
    var operatingSystemVersionString: String { get }
}

public enum ServerHealth: Equatable, Sendable {
    case ready
    case asleep
    case loading
    case unreachable
    case unexpected(String)
}

public struct HealthPolicy: Equatable, Sendable {
    public var firstInterval: Duration
    public var maxInterval: Duration
    public var slowLoadNotice: Duration
    public var noAnswerLimit: Duration
    public var sleepCheckInterval: Duration
    public var stableRuntimeInterval: Duration

    public init(
        firstInterval: Duration,
        maxInterval: Duration,
        slowLoadNotice: Duration,
        noAnswerLimit: Duration,
        sleepCheckInterval: Duration = .seconds(5),
        stableRuntimeInterval: Duration = .seconds(60)
    ) {
        self.firstInterval = firstInterval
        self.maxInterval = maxInterval
        self.slowLoadNotice = slowLoadNotice
        self.noAnswerLimit = noAnswerLimit
        self.sleepCheckInterval = sleepCheckInterval
        self.stableRuntimeInterval = stableRuntimeInterval
    }

    public static let standard = HealthPolicy(
        firstInterval: .milliseconds(250),
        maxInterval: .seconds(2),
        slowLoadNotice: .seconds(180),
        noAnswerLimit: .seconds(120)
    )

    public func interval(after previous: Duration) -> Duration {
        min(previous * 2, maxInterval)
    }
}
