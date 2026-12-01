import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ServerSupervisor {
    public private(set) var state: ServerState = .stopped
    public private(set) var config: ServerConfig

    public static let maxCrashRestarts = 3

    private struct RunningHandle {
        let token: UUID
        let process: any ManagedProcess
    }

    private enum ConfigStatus {
        case loaded
        case unreadable(String)
    }

    private let configStore: any ServerConfigStore
    private let secretStore: any NetworkSecretStore
    private let runtime: any InferenceRuntime
    private let modelStorage: any ModelStorage
    private let system: any SystemEnvironment
    private let stopGracePeriod: Duration
    private let crashRestartDelay: Duration
    private let healthPollInterval: Duration
    private let healthPollAttempts: Int

    private var configStatus: ConfigStatus = .loaded
    private var running: RunningHandle?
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

    public var port: ServerPort {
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

    public var supportsImages: Bool {
        if case .ready(let images) = state {
            return images
        }
        return config.mmprojPath != nil
    }

    public var serverMemoryBytes: UInt64? {
        running?.process.memoryBytes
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

    public func setNetworkPassword(_ password: NetworkPassword) throws {
        try secretStore.savePassword(password)
        if case .shared(.password) = config.networkBinding {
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
        await Self.fileSize(using: modelStorage, atPath: config.modelPath)
    }

    @concurrent
    private nonisolated static func fileSize(using storage: any ModelStorage, atPath path: String) async -> Int64? {
        storage.fileSize(atPath: path)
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

    private func useLocalModel(modelPath: String, mmprojPath: String?, alias: String? = nil) {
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
        guard case .loaded = configStatus, running == nil else { return }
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

        let secretFile: URL?
        switch config.networkBinding {
        case .loopbackOnly, .shared(.none):
            secretFile = nil
        case .shared(.apiKey):
            do {
                try secretStore.ensureAPIKey()
            } catch {
                state = .failed("Could not create the API key: \(error.localizedDescription)")
                return
            }
            secretFile = secretStore.secretLocation(for: .apiKey)
        case .shared(.password):
            guard hasNetworkPassword else {
                state = .failed("Set a network password, or turn off network access")
                return
            }
            secretFile = secretStore.secretLocation(for: .password)
        }

        let launchToken = UUID()
        let launched: ServerLaunchResult
        do {
            launched = try runtime.start(config: config, secretFile: secretFile, stopGracePeriod: stopGracePeriod) { [weak self] status in
                Task { @MainActor in
                    self?.processExited(token: launchToken, status: status)
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
            return
        }
        running = RunningHandle(token: launchToken, process: launched.process)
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
            switch configStatus {
            case .unreadable(let reason):
                state = .failed(reason)
            case .loaded:
                start()
            }
        }
    }

    public func waitForPendingRestart() async {
        await transition?.value
    }

    private func loadConfig() {
        do {
            config = try configStore.loadOrCreate()
            configStatus = .loaded
        } catch {
            let reason = "Config file unreadable: \(error.localizedDescription)"
            configStatus = .unreadable(reason)
            state = .failed(reason)
        }
    }

    private func updateConfig(_ change: (inout ServerConfig) -> Void) {
        do {
            var latest = try configStore.loadOrCreate()
            change(&latest)
            try configStore.save(latest)
            config = latest
            configStatus = .loaded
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
        let current = running?.process
        running = nil
        return current
    }

    private func cancelBackgroundWork() {
        healthTask?.cancel()
        healthTask = nil
        crashRestartTask?.cancel()
        crashRestartTask = nil
    }

    private func processExited(token: UUID, status: Int32) {
        guard running?.token == token else { return }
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
