import Foundation
import Observation
import VerdictDomain

@MainActor
@Observable
public final class ServerSupervisor {
    public private(set) var state: ServerState = .stopped
    public private(set) var config: ServerConfig
    public private(set) var configError: String?
    public private(set) var configNotice: String?
    public private(set) var loadingNotice: String?
    public private(set) var isAsleep = false

    static let maxCrashRestarts = 3

    private struct RunningHandle {
        let token: UUID
        let process: any ManagedProcess
        let imagesEnabled: Bool
        var readySince: ContinuousClock.Instant?
    }

    private enum ConfigStatus {
        case loaded(ServerConfig)
        case unreadable(String)
    }

    private let configStore: any ServerConfigStore
    private let secretStore: any NetworkSecretStore
    private let runtime: any InferenceRuntime
    private let modelStorage: any ModelStorage
    private let system: any SystemEnvironment
    private let stopGracePeriod: Duration
    private let crashRestartDelay: Duration
    private let healthPolicy: HealthPolicy

    private var configStatus: ConfigStatus
    private var running: RunningHandle?
    private var stoppingProcesses: [any ManagedProcess] = []
    private var healthTask: Task<Void, Never>?
    private var crashRestartTask: Task<Void, Never>?
    private var transition: Task<Void, Never>?
    private var crashRestarts = 0
    private var relaunchAfterStopping = false

    public init(
        configStore: any ServerConfigStore,
        secretStore: any NetworkSecretStore,
        runtime: any InferenceRuntime,
        modelStorage: any ModelStorage,
        system: any SystemEnvironment,
        stopGracePeriod: Duration = .seconds(5),
        crashRestartDelay: Duration = .seconds(1),
        healthPolicy: HealthPolicy = .standard
    ) {
        self.configStore = configStore
        self.secretStore = secretStore
        self.runtime = runtime
        self.modelStorage = modelStorage
        self.system = system
        self.stopGracePeriod = stopGracePeriod
        self.crashRestartDelay = crashRestartDelay
        self.healthPolicy = healthPolicy
        let initial = ServerConfig.defaultConfig(modelsRoot: modelStorage.root, physicalMemory: system.physicalMemoryBytes)
        self.config = initial
        self.configStatus = .loaded(initial)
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

    public var idleSleepMinutes: Int {
        get { config.idleSleepMinutes }
        set {
            guard newValue != config.idleSleepMinutes else { return }
            updateConfig { $0.idleSleepMinutes = max(newValue, 0) }
        }
    }

    public var kvCacheType: KVCacheType {
        get { config.kvCacheType }
        set {
            guard newValue != config.kvCacheType else { return }
            updateConfig { $0.kvCacheType = newValue }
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
        return config.mmprojPath.map(modelStorage.fileExists(atPath:)) ?? false
    }

    public var serverMemoryBytes: UInt64? {
        running?.process.memoryBytes
    }

    public var physicalMemoryBytes: UInt64 {
        system.physicalMemoryBytes
    }

    public var networkDecisionsURL: URL? {
        config.networkDecisionsURL(hostName: system.hostName)
    }

    public var networkBaseURL: URL? {
        config.networkBaseURL(hostName: system.hostName)
    }

    public func readAPIKey() throws -> NetworkSecret {
        try secretStore.readSecret(.apiKey)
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

    public func useModel(_ release: ModelRelease, in folder: URL? = nil) {
        let folder = folder ?? modelStorage.folder(for: release)
        let selected = folder.appending(path: release.model.name).resolvingSymlinksInPath()
        func usesSelectedFile(_ config: ServerConfig) -> Bool {
            URL(filePath: config.modelPath).resolvingSymlinksInPath().path == selected.path
        }
        if usesSelectedFile(config), config.mmprojPath != nil {
            start()
            return
        }
        let memory = system.physicalMemoryBytes
        updateConfig { config in
            if usesSelectedFile(config) {
                config.mmprojPath = config.mmprojPath ?? folder.appending(path: release.projector.name).path(percentEncoded: false)
                return
            }
            release.apply(to: &config, folder: folder)
            release.applyRuntimeDefaults(to: &config, physicalMemory: memory)
        }
    }

    public var recommendedRuntime: RuntimeSizes? {
        guard let release = catalogRelease(for: config) else { return nil }
        let recommended = release.runtimeDefaults(forPhysicalMemory: system.physicalMemoryBytes, below: config.failedRuntimeSizes).sizes
        return recommended == config.runtimeSizes ? nil : recommended
    }

    public func useRecommendedRuntime() {
        let memory = system.physicalMemoryBytes
        updateConfig { config in
            guard let release = catalogRelease(for: config) else { return }
            config.runtimeSizes = release.runtimeDefaults(forPhysicalMemory: memory, below: config.failedRuntimeSizes).sizes
            config.runtimeTuning = .automatic
        }
    }

    private func followingRecommendation(_ config: ServerConfig) -> ServerConfig {
        config.followingRecommendation(of: catalogRelease(for: config), physicalMemory: system.physicalMemoryBytes)
    }

    private func catalogRelease(for config: ServerConfig) -> ModelRelease? {
        ModelRelease.catalog.first { modelStorage.matches($0, config: config) }
    }

    public func useLocalModel(at modelURL: URL) throws -> ModelRelease? {
        let path = modelURL.path(percentEncoded: false)
        guard let name = GGUFFileName(path: path) else {
            throw LocalModelError.notGGUF(modelURL.lastPathComponent)
        }
        guard !name.isProjector else {
            throw LocalModelError.isProjector(name.fileName)
        }
        if let first = name.firstShardFileName {
            throw LocalModelError.notFirstShard(first)
        }
        let candidate = ServerConfig(modelPath: path, mmprojPath: nil)
        if let release = catalogRelease(for: candidate) {
            return release
        }
        let projector = try modelStorage.siblingProjector(nextTo: modelURL)
        updateConfig { config in
            config.modelPath = path
            config.mmprojPath = projector?.path(percentEncoded: false)
            config.modelAlias = name.alias
        }
        return nil
    }

    public func start() {
        guard running == nil, !relaunchAfterStopping else { return }
        cancelBackgroundWork()
        crashRestarts = 0
        guard stoppingProcesses.isEmpty, transition == nil, !runtime.hasLeftoverServer() else {
            state = .loading
            relaunchAfterStopping = true
            drainStoppingProcesses()
            return
        }
        launch()
    }

    public func stop() {
        transition?.cancel()
        transition = nil
        relaunchAfterStopping = false
        cancelBackgroundWork()
        let processes = [detachProcess()].compactMap { $0 } + stoppingProcesses
        stoppingProcesses = []
        for process in processes {
            process.stopSynchronously(gracePeriod: stopGracePeriod)
        }
        state = .stopped
    }

    public func restart() {
        crashRestarts = 0
        loadConfig()
        cancelBackgroundWork()
        if let process = detachProcess() {
            stoppingProcesses.append(process)
        }
        if case .loaded = configStatus {
            state = .loading
        }
        relaunchAfterStopping = true
        drainStoppingProcesses()
    }

    func waitForPendingRestart() async {
        await transition?.value
    }

    private func drainStoppingProcesses() {
        guard transition == nil else { return }
        transition = Task { [weak self] in
            await self?.finishTransition()
        }
    }

    private func finishTransition() async {
        while let process = stoppingProcesses.first {
            await process.stop(gracePeriod: stopGracePeriod)
            guard !Task.isCancelled else { return }
            stoppingProcesses.removeAll { $0 === process }
        }
        if runtime.hasLeftoverServer() {
            await runtime.reclaimLeftoverServer(gracePeriod: stopGracePeriod)
            guard !Task.isCancelled else { return }
        }
        transition = nil
        guard relaunchAfterStopping else { return }
        relaunchAfterStopping = false
        launch()
    }

    private func launch() {
        guard running == nil else { return }
        if case .unreadable(let reason) = configStatus {
            state = .failed(reason)
            return
        }
        guard !needsModel else {
            state = .failed("Model not found")
            return
        }

        let secretFile: URL?
        do {
            secretFile = try config.networkBinding.secretKind.map(secretStore.prepareLaunchSecret)
        } catch {
            state = .failed(error.localizedDescription)
            return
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
        running = RunningHandle(token: launchToken, process: launched.process, imagesEnabled: launched.imagesEnabled)
        state = .loading
        pollHealth(token: launchToken)
    }

    private func loadConfig() {
        do {
            let stored = try configStore.load()
            applyStoredConfig(stored)
            guard config != stored.config else { return }

            let saved: Bool
            do {
                saved = try configStore.save(config, replacing: stored.config)
            } catch {
                configError = "Could not save the recommended context: \(error.localizedDescription)"
                return
            }
            if saved {
                configStatus = .loaded(config)
            } else {
                applyStoredConfig(try configStore.load())
            }
        } catch {
            let reason = "Config file unreadable: \(error.localizedDescription)"
            configStatus = .unreadable(reason)
            state = .failed(reason)
        }
    }

    private func applyStoredConfig(_ stored: StoredServerConfig) {
        config = followingRecommendation(stored.config)
        configNotice = stored.repairs.isEmpty ? nil : stored.repairs.joined(separator: " ")
        configStatus = .loaded(stored.config)
        configError = nil
    }

    private func updateConfig(_ change: (inout ServerConfig) -> Void) {
        do {
            var latest = followingRecommendation(try configStore.load().config)
            change(&latest)
            try configStore.save(latest)
        } catch {
            configError = "Could not update config: \(error.localizedDescription)"
            return
        }
        configError = nil
        restart()
    }

    private func detachProcess() -> (any ManagedProcess)? {
        let current = running?.process
        running = nil
        return current
    }

    private func cancelBackgroundWork() {
        healthTask?.cancel()
        healthTask = nil
        loadingNotice = nil
        isAsleep = false
        crashRestartTask?.cancel()
        crashRestartTask = nil
    }

    private func processExited(token: UUID, status: Int32) {
        guard let handle = running, handle.token == token else { return }
        cancelBackgroundWork()
        _ = detachProcess()
        if status == InferenceExitStatus.startupOutOfMemory {
            lowerRuntimeAfterStartupOutOfMemory()
            return
        }
        if let readySince = handle.readySince,
           status != InferenceExitStatus.computeFailed || ContinuousClock.now - readySince >= healthPolicy.stableRuntimeInterval {
            crashRestarts = 0
        }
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
            self?.launch()
        }
    }

    private func lowerRuntimeAfterStartupOutOfMemory() {
        let failed = config.runtimeSizes
        let reason = outOfMemoryReason(for: failed)
        do {
            let stored = try configStore.load().config
            guard case .loaded(let original) = configStatus, stored == original else {
                restart()
                return
            }
            guard config.runtimeTuning == .automatic,
                  ModelRelease.verdictChosenRuntimeSizes.contains(failed),
                  let release = catalogRelease(for: config),
                  let lower = release.smallerRuntime(than: failed) else {
                state = .failed(reason)
                return
            }
            var fallback = config
            fallback.recordOutOfMemory()
            fallback.runtimeSizes = lower.sizes
            let saved = try configStore.save(fallback, replacing: stored)
            configError = nil
            restart()
            guard saved, config == fallback else { return }
            configNotice = "The GPU ran out of memory with a batch of \(failed.batchSize.formatted()) tokens, "
                + "so Verdict now uses a batch of \(config.batchSize.formatted()) and a context of \(config.contextSize.formatted())."
        } catch {
            configError = "Could not update config: \(error.localizedDescription)"
            state = .failed(reason)
        }
    }

    private func outOfMemoryReason(for failed: RuntimeSizes) -> String {
        let cause = "The GPU ran out of memory loading the model with a context of \(failed.contextSize.formatted()) tokens and a batch of \(failed.batchSize.formatted()). "
        guard let recommended = recommendedRuntime, recommended.isSmaller(than: failed) else {
            return cause + "Lower contextSize and batchSize in config.json, or choose a smaller model. See the server log."
        }
        return cause + "Choose Use Recommended on the Model page to use a context of \(recommended.contextSize.formatted()) and a batch of \(recommended.batchSize.formatted()), "
            + "or lower contextSize and batchSize in config.json. See the server log."
    }

    private func pollHealth(token: UUID) {
        let url = config.healthURL
        let port = config.port
        let runtime = runtime
        let policy = healthPolicy
        healthTask = Task { [weak self] in
            let clock = ContinuousClock()
            let started = clock.now
            var lastAnswer = started
            var interval = policy.firstInterval
            while !Task.isCancelled {
                let health = await runtime.health(at: url)
                guard !Task.isCancelled, let self, let running = self.running, running.token == token else { return }
                switch health {
                case .ready, .asleep:
                    self.running?.readySince = clock.now
                    self.loadingNotice = nil
                    self.isAsleep = health == .asleep
                    self.state = .ready(images: running.imagesEnabled)
                    if self.config.idleSleepSeconds != nil {
                        self.watchSleep(token: token)
                    }
                    return
                case .loading:
                    lastAnswer = clock.now
                case .unreachable, .unexpected:
                    break
                }
                let now = clock.now
                if now - lastAnswer >= policy.noAnswerLimit {
                    self.abandonUnresponsiveServer(Self.unresponsiveReason(health, port: port, after: policy.noAnswerLimit))
                    return
                }
                if self.loadingNotice == nil, now - started >= policy.slowLoadNotice {
                    self.loadingNotice = "Still loading after \(Self.spoken(now - started)). Large models on slow disks can take longer; the server log shows progress."
                }
                try? await Task.sleep(for: interval)
                interval = policy.interval(after: interval)
            }
        }
    }

    private func watchSleep(token: UUID) {
        let url = config.healthURL
        let port = config.port
        let runtime = runtime
        let policy = healthPolicy
        healthTask = Task { [weak self] in
            let clock = ContinuousClock()
            var lastAnswer = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: policy.sleepCheckInterval)
                let health = await runtime.health(at: url)
                guard !Task.isCancelled, let self, self.running?.token == token else { return }
                switch health {
                case .asleep, .ready, .loading:
                    lastAnswer = clock.now
                    let asleep = health == .asleep
                    if health != .loading, self.isAsleep != asleep { self.isAsleep = asleep }
                case .unreachable, .unexpected:
                    if clock.now - lastAnswer >= policy.noAnswerLimit {
                        self.abandonUnresponsiveServer(Self.unresponsiveReason(health, port: port, after: policy.noAnswerLimit))
                        return
                    }
                }
            }
        }
    }

    private func abandonUnresponsiveServer(_ reason: String) {
        guard let process = detachProcess() else { return }
        cancelBackgroundWork()
        stoppingProcesses.append(process)
        state = .failed(reason)
        drainStoppingProcesses()
    }

    private static func unresponsiveReason(_ health: ServerHealth, port: ServerPort, after limit: Duration) -> String {
        switch health {
        case .unexpected(let reply):
            "llama-server kept answering its health check with \(reply) for \(spoken(limit)), so Verdict stopped it. See the server log."
        case .ready, .asleep, .loading, .unreachable:
            "llama-server did not answer on port \(port) for \(spoken(limit)), so Verdict stopped it. See the server log."
        }
    }

    private static func spoken(_ duration: Duration) -> String {
        duration.formatted(.units(allowed: [.minutes, .seconds], width: .wide, maximumUnitCount: 1))
    }
}
