import Darwin
import Foundation
import Observation

@MainActor
@Observable
public final class ServerSupervisor {
    public private(set) var state: ServerState = .stopped
    public private(set) var config: ServerConfig = .defaultValue

    public static let logURL = URL.libraryDirectory.appending(path: "Logs/Verdict/server.log")
    static let maxCrashRestarts = 3
    nonisolated static let logRotationSize: Int64 = 10_000_000

    private let executableURL: URL?
    private let configURL: URL
    private let stopGracePeriod: Duration
    private let crashRestartDelay: Duration
    private var configError: String?
    private var process: Process?
    private var stopping: Process?
    private var healthTask: Task<Void, Never>?
    private var crashRestartTask: Task<Void, Never>?
    private var transition: Task<Void, Never>?
    private var crashRestarts = 0

    public init(
        executableURL: URL?,
        configURL: URL = ServerConfig.fileURL,
        logURL: URL = ServerSupervisor.logURL,
        stopGracePeriod: Duration = .seconds(5),
        crashRestartDelay: Duration = .seconds(1)
    ) {
        self.executableURL = executableURL
        self.configURL = configURL
        self.serverLogURL = logURL
        self.stopGracePeriod = stopGracePeriod
        self.crashRestartDelay = crashRestartDelay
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

    public let serverLogURL: URL

    public var apiKeyURL: URL {
        configURL.deletingLastPathComponent().appending(path: "api-key")
    }

    public func readAPIKey() throws -> String {
        do {
            return try ServerAPIKey.read(at: apiKeyURL)
        } catch {
            throw ServerAPIKey.KeyError.missing
        }
    }

    public var passwordURL: URL {
        configURL.deletingLastPathComponent().appending(path: "network-password")
    }

    public var hasNetworkPassword: Bool {
        (try? ServerAPIKey.read(at: passwordURL)) != nil
    }

    public func setNetworkPassword(_ password: String) throws {
        try ServerAPIKey.savePassword(password, to: passwordURL)
        if config.shareOnNetwork, config.networkAuth == .password {
            restart()
        }
    }

    private var secretURL: URL {
        config.networkAuth == .password ? passwordURL : apiKeyURL
    }

    public var requestSecretURL: URL? {
        config.shareOnNetwork && config.networkAuth != .none ? secretURL : nil
    }

    public var serverMemoryBytes: UInt64? {
        guard let pid = process?.processIdentifier else { return nil }
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return status == 0 ? usage.ri_phys_footprint : nil
    }

    public var needsModel: Bool {
        !FileManager.default.fileExists(atPath: config.modelPath)
    }

    var pidFileURL: URL {
        configURL.deletingLastPathComponent().appending(path: "server.pid")
    }

    public func useModel(
        _ release: ModelRelease,
        root: URL = ModelRelease.modelsRoot,
        applyRuntimeDefaults: Bool = false,
        physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) {
        updateConfig { config in
            release.apply(to: &config, root: root)
            if applyRuntimeDefaults {
                release.applyRuntimeDefaults(to: &config, physicalMemory: physicalMemory)
            }
        }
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

    public var kvCacheType: KVCacheType {
        get { config.kvCacheType ?? .f16 }
        set {
            let stored: KVCacheType? = newValue == .f16 ? nil : newValue
            guard stored != config.kvCacheType else { return }
            updateConfig { $0.kvCacheType = stored }
        }
    }

    public func start() {
        guard configError == nil, process == nil else { return }
        guard let executableURL else {
            state = .failed("llama-server is missing from the app bundle")
            return
        }
        guard !needsModel else {
            state = .failed("Model not found")
            return
        }
        Self.stopLeftoverServer(recordedIn: pidFileURL, executable: executableURL, gracePeriod: stopGracePeriod)
        guard !PortProbe.hasListener(onLoopbackPort: config.port) else {
            state = .failed("Port \(config.port) is in use")
            return
        }

        if config.shareOnNetwork {
            switch config.networkAuth {
            case .apiKey:
                do {
                    try ServerAPIKey.ensure(at: apiKeyURL)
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

        var runConfig = config
        if let mmproj = runConfig.mmprojPath, !FileManager.default.fileExists(atPath: mmproj) {
            runConfig.mmprojPath = nil
        }

        let log: FileHandle
        do {
            log = try Self.openLog(at: serverLogURL)
        } catch {
            state = .failed("Could not open log: \(error.localizedDescription)")
            return
        }

        let child = Process()
        child.executableURL = executableURL
        child.arguments = runConfig.serverArguments(secretFile: secretURL)
        child.standardOutput = log
        child.standardError = log
        child.terminationHandler = { [weak self] finished in
            let pid = finished.processIdentifier
            let status = finished.terminationStatus
            Task { @MainActor in self?.childExited(pid: pid, status: status) }
        }

        do {
            try child.run()
        } catch {
            state = .failed("Could not start server: \(error.localizedDescription)")
            return
        }
        process = child
        try? Data("\(child.processIdentifier)\n".utf8).write(to: pidFileURL, options: .atomic)
        state = .loading
        pollHealth(images: runConfig.mmprojPath != nil)
    }

    public func stop() {
        transition?.cancel()
        transition = nil
        cancelBackgroundWork()
        for child in [detachProcess(), stopping].compactMap({ $0 }) {
            Self.terminate(child, within: stopGracePeriod)
        }
        stopping = nil
        removePidFile()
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

    func waitForPendingRestart() async {
        await transition?.value
    }

    private func loadConfig() {
        do {
            config = try ServerConfig.loadOrCreate(at: configURL)
            configError = nil
        } catch {
            let reason = "Config file unreadable: \(error.localizedDescription)"
            configError = reason
            state = .failed(reason)
        }
    }

    private func updateConfig(_ change: (inout ServerConfig) -> Void) {
        do {
            var latest = try ServerConfig.loadOrCreate(at: configURL)
            change(&latest)
            try latest.save(to: configURL)
        } catch {
            state = .failed("Could not update config: \(error.localizedDescription)")
            return
        }
        restart()
    }

    private func stopWithoutBlocking() async {
        cancelBackgroundWork()
        guard let child = detachProcess() else { return }
        stopping = child
        child.terminate()
        if await !Self.exited(child, within: stopGracePeriod), !Task.isCancelled {
            kill(child.processIdentifier, SIGKILL)
            _ = await Self.exited(child, within: .seconds(5))
        }
        guard !Task.isCancelled else { return }
        stopping = nil
        removePidFile()
        state = .stopped
    }

    private func detachProcess() -> Process? {
        let child = process
        process = nil
        return child
    }

    private func cancelBackgroundWork() {
        healthTask?.cancel()
        healthTask = nil
        crashRestartTask?.cancel()
        crashRestartTask = nil
    }

    private func removePidFile() {
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    private func childExited(pid: Int32, status: Int32) {
        guard process?.processIdentifier == pid else { return }
        healthTask?.cancel()
        healthTask = nil
        _ = detachProcess()
        removePidFile()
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
        healthTask = Task { [weak self] in
            for _ in 0..<360 {
                if Task.isCancelled { return }
                if await Self.isHealthy(url) {
                    self?.crashRestarts = 0
                    self?.state = .ready(images: images)
                    return
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            self?.state = .failed("Server did not become ready, see log")
        }
    }

    private struct Health: Decodable {
        let status: String
    }

    private nonisolated static func isHealthy(_ url: URL) async -> Bool {
        var request = URLRequest(url: url)
        request.timeoutInterval = 1
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let health = try? JSONDecoder().decode(Health.self, from: data)
        else { return false }
        return health.status == "ok"
    }

    private static func terminate(_ child: Process, within gracePeriod: Duration) {
        child.terminate()
        let deadline = ContinuousClock.now + gracePeriod
        while child.isRunning, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if child.isRunning {
            kill(child.processIdentifier, SIGKILL)
        }
        child.waitUntilExit()
    }

    private static func exited(_ child: Process, within limit: Duration) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while child.isRunning, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return !child.isRunning
    }

    nonisolated static func stopLeftoverServer(recordedIn pidFile: URL, executable: URL, gracePeriod: Duration) {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0
        else { return }
        guard executablePath(of: pid) == executable.resolvingSymlinksInPath().path(percentEncoded: false) else {
            try? FileManager.default.removeItem(at: pidFile)
            return
        }
        guard parentPID(of: pid) == 1 else { return }
        try? FileManager.default.removeItem(at: pidFile)
        kill(pid, SIGTERM)
        let deadline = ContinuousClock.now + gracePeriod
        while kill(pid, 0) == 0, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if kill(pid, 0) == 0 {
            kill(pid, SIGKILL)
        }
    }

    nonisolated static func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    nonisolated static func executablePath(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        let path = String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return URL(filePath: path).resolvingSymlinksInPath().path(percentEncoded: false)
    }

    nonisolated static func openLog(at url: URL) throws -> FileHandle {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rotationFailure = rotateLog(at: url, beyond: logRotationSize)
        let path = url.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        if let rotationFailure {
            try handle.write(contentsOf: Data("Verdict: \(rotationFailure)\n".utf8))
        }
        return handle
    }

    nonisolated static func rotateLog(at url: URL, beyond limit: Int64) -> String? {
        let path = url.path(percentEncoded: false)
        let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber
        guard let size, size.int64Value > limit else { return nil }
        let previous = url.appendingPathExtension("1").path(percentEncoded: false)
        guard rename(path, previous) == 0 else {
            return "could not rotate the log (errno \(errno)), it keeps growing"
        }
        return nil
    }
}
