import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ServerSupervisor {
    public private(set) var state: ServerState = .stopped
    public private(set) var config: ServerConfig

    public static let maxCrashRestarts = 3

    private let configStore: any ServerConfigStore
    private let secretStore: any NetworkSecretStore
    private let runtime: any InferenceRuntime
    private let modelStorage: any ModelStorage
    private let system: any SystemEnvironment
    private let stopGracePeriod: Duration
    private let crashRestartDelay: Duration
    private let healthPollInterval: Duration
    private let healthPollAttempts: Int

    private var configError: String?
    private var activeProcess: (any ManagedProcess)?
    private var stoppingProcess: (any ManagedProcess)?
    private var healthTask: Task<Void, Never>?
    private var crashRestartTask: Task<Void, Never>?
    private var transition: Task<Void, Never>?
    private var crashRestarts = 0

    public init(
        configStore: any ServerConfigStore,
        secretStore: any NetworkSecretStore,
        runtime: any InferenceRuntime,
        modelStorage: any ModelStorage,
        system: any SystemEnvironment,
        stopGracePeriod: Duration = .seconds(5),
        crashRestartDelay: Duration = .seconds(1),
        healthPollInterval: Duration = .milliseconds(500),
        healthPollAttempts: Int = 360
    ) {
        self.configStore = configStore
        self.secretStore = secretStore
        self.runtime = runtime
        self.modelStorage = modelStorage
        self.system = system
        self.stopGracePeriod = stopGracePeriod
        self.crashRestartDelay = crashRestartDelay
        self.healthPollInterval = healthPollInterval
        self.healthPollAttempts = healthPollAttempts
        self.config = ServerConfig.defaultConfig(modelsRoot: modelStorage.root)
        loadConfig()
    }

    public var port: Int {
        get { config.port }
        set {
            guard newValue != config.port else { return }
            updateConfig { $0.port = newValue }
        }
    }

    public var shareOnNetwork: Bool {
        get { config.shareOnNetwork }
        set {
            guard newValue != config.shareOnNetwork else { return }
            updateConfig { $0.shareOnNetwork = newValue }
        }
    }

    public var networkAuth: NetworkAuth {
        get { config.networkAuth }
        set {
            guard newValue != config.networkAuth else { return }
            updateConfig { $0.networkAuth = newValue }
        }
    }

    public var kvCacheType: KVCacheType {
        get { config.kvCacheType ?? .f16 }
        set {
            let stored: KVCacheType? = newValue == .f16 ? nil : newValue
            guard stored != config.kvCacheType else { return }
            updateConfig { $0.kvCacheType = stored }
        }
    }

    public var hasNetworkPassword: Bool {
        secretStore.hasPassword()
    }

    public var requiresNetworkSecret: Bool {
        config.requiresNetworkSecret
    }

    public var needsModel: Bool {
        !modelStorage.fileExists(atPath: config.modelPath)
    }

    public var serverMemoryBytes: UInt64? {
        activeProcess?.memoryBytes
    }

    public var physicalMemoryBytes: UInt64 {
        system.physicalMemoryBytes
    }

    public var networkDecisionsURL: URL {
        config.networkDecisionsURL(hostName: system.hostName)
    }

    public var networkBaseURL: URL {
        config.networkBaseURL(hostName: system.hostName)
    }

    public func readAPIKey() throws -> String {
        try secretStore.readAPIKey()
    }

    public func setNetworkPassword(_ password: String) throws {
        try secretStore.savePassword(password)
        if config.shareOnNetwork, config.networkAuth == .password {
            restart()
        }
    }

    public func validatePortInput(_ text: String) -> PortInput {
        switch PortInput(text) {
        case .invalid(let message):
            return .invalid(message)
        case .valid(let candidate) where candidate == config.port:
            return .valid(candidate)
        case .valid(let candidate) where runtime.hasListener(onLoopbackPort: candidate):
            return .invalid("Port \(candidate) is in use by another app.")
        case .valid(let candidate):
            return .valid(candidate)
        }
    }

    public func diagnosticSummary(appVersion: String) -> String {
        config.diagnosticSummary(
            state: state,
            appVersion: appVersion,
            systemVersion: system.operatingSystemVersionString
        )
    }

    public func currentModelFileSize() async -> Int64? {
        let storage = modelStorage
        let path = config.modelPath
        return await Task.detached { storage.fileSize(atPath: path) }.value
    }

    public func useModel(
        _ release: ModelRelease,
        applyRuntimeDefaults: Bool = false,
        physicalMemory: UInt64? = nil
    ) {
        let root = modelStorage.root
        let memory = physicalMemory ?? system.physicalMemoryBytes
        updateConfig { config in
            release.apply(to: &config, root: root)
            if applyRuntimeDefaults {
                release.applyRuntimeDefaults(to: &config, physicalMemory: memory)
            }
        }
    }

    public func useLocalModel(at modelURL: URL) {
        let projectorURL = modelStorage.siblingProjector(nextTo: modelURL)
        useLocalModel(
            modelPath: modelURL.path(percentEncoded: false),
            mmprojPath: projectorURL?.path(percentEncoded: false),
            alias: ModelRelease.inferredAlias(from: modelURL)
        )
    }

    public func useLocalModel(modelPath: String, mmprojPath: String?, alias: String? = nil) {
        updateConfig { config in
            config.modelPath = modelPath
            config.mmprojPath = mmprojPath
            if let alias, !alias.isEmpty {
                config.modelAlias = alias
            } else {
                config.modelAlias = URL(filePath: modelPath).deletingPathExtension().lastPathComponent
            }
        }
    }

    public func start() {
        guard configError == nil, activeProcess == nil else { return }
        guard runtime.isExecutableAvailable else {
            state = .failed(InferenceLaunchError.executableMissing.localizedDescription)
            return
        }
        guard !needsModel else {
            state = .failed("Model not found")
            return
        }
        guard !runtime.hasListener(onLoopbackPort: config.port) else {
            state = .failed("Port \(config.port) is in use")
            return
        }

        if config.shareOnNetwork {
            switch config.networkAuth {
            case .apiKey:
                do {
                    try secretStore.ensureAPIKey()
                } catch {
                    state = .failed("Could not create the API key: \(error.localizedDescription)")
                    return
                }
            case .password:
                guard hasNetworkPassword else {
                    state = .failed("Set a network password, or turn off network access")
                    return
                }
            case .none:
                break
            }
        }

        let secretFile = config.requiresNetworkSecret ? secretStore.secretLocation(for: config.networkAuth) : nil
        let launched: ServerLaunchResult
        let launchToken = UUID()
        activeLaunchToken = launchToken
        do {
            launched = try runtime.start(config: config, secretFile: secretFile, stopGracePeriod: stopGracePeriod) { [weak self] status in
                Task { @MainActor in
                    self?.processExited(token: launchToken, status: status)
                }
            }
        } catch {
            activeLaunchToken = nil
            state = .failed(error.localizedDescription)
            return
        }
        activeProcess = launched.process
        state = .loading
        pollHealth(images: launched.imagesEnabled)
    }

    public func stop() {
        transition?.cancel()
        transition = nil
        cancelBackgroundWork()
        let processes: [any ManagedProcess] = [detachProcess(), stoppingProcess].compactMap { $0 }
        stoppingProcess = nil
        for process in processes {
            process.stopSynchronously(gracePeriod: stopGracePeriod)
        }
        state = .stopped
    }

    public func restart() {
        crashRestarts = 0
        loadConfig()
        let previous = transition
        transition = Task {
            await previous?.value
            await stopWithoutBlocking()
            guard !Task.isCancelled else { return }
            if let configError {
                state = .failed(configError)
            } else {
                start()
            }
        }
    }

    public func waitForPendingRestart() async {
        await transition?.value
    }

    private var activeLaunchToken: UUID?

    private func loadConfig() {
        do {
            config = try configStore.loadOrCreate()
            configError = nil
        } catch {
            let reason = "Config file unreadable: \(error.localizedDescription)"
            configError = reason
            state = .failed(reason)
        }
    }

    private func updateConfig(_ change: (inout ServerConfig) -> Void) {
        do {
            var latest = try configStore.loadOrCreate()
            change(&latest)
            try configStore.save(latest)
            config = latest
            configError = nil
        } catch {
            state = .failed("Could not update config: \(error.localizedDescription)")
            return
        }
        restart()
    }

    private func stopWithoutBlocking() async {
        cancelBackgroundWork()
        guard let process = detachProcess() else { return }
        stoppingProcess = process
        await process.stop(gracePeriod: stopGracePeriod)
        guard !Task.isCancelled else { return }
        stoppingProcess = nil
        state = .stopped
    }

    private func detachProcess() -> (any ManagedProcess)? {
        let current = activeProcess
        activeProcess = nil
        activeLaunchToken = nil
        return current
    }

    private func cancelBackgroundWork() {
        healthTask?.cancel()
        healthTask = nil
        crashRestartTask?.cancel()
        crashRestartTask = nil
    }

    private func processExited(token: UUID, status: Int32) {
        guard activeLaunchToken == token else { return }
        healthTask?.cancel()
        healthTask = nil
        _ = detachProcess()
        guard crashRestarts < Self.maxCrashRestarts else {
            state = .failed("Server stopped (exit \(status)) after \(Self.maxCrashRestarts) restarts, see log")
            return
        }
        crashRestarts += 1
        state = .restarting(attempt: crashRestarts, of: Self.maxCrashRestarts)
        let backoff = crashRestartDelay * (1 << (crashRestarts - 1))
        crashRestartTask = Task { [weak self] in
            try? await Task.sleep(for: backoff)
            guard !Task.isCancelled else { return }
            self?.start()
        }
    }

    private func pollHealth(images: Bool) {
        let url = config.healthURL
        let runtime = runtime
        let interval = healthPollInterval
        let attempts = healthPollAttempts
        healthTask = Task { [weak self] in
            for _ in 0..<attempts {
                if Task.isCancelled { return }
                if await runtime.isHealthy(at: url) {
                    self?.crashRestarts = 0
                    self?.state = .ready(images: images)
                    return
                }
                try? await Task.sleep(for: interval)
            }
            self?.state = .failed("Server did not become ready, see log")
        }
    }
}
