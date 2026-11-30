import Foundation
import Observation

/// Runs the bundled llama-server as a child process and tracks whether it can answer.
@MainActor
@Observable
public final class ServerSupervisor {
    public private(set) var state: ServerState = .stopped
    public private(set) var config: ServerConfig = .defaultValue

    public static let logURL = URL.libraryDirectory.appending(path: "Logs/Verdict/server.log")

    private let executableURL: URL?
    private let configURL: URL
    private let stopGracePeriod: Duration
    private var configError: String?
    private var process: Process?
    private var healthTask: Task<Void, Never>?

    public init(executableURL: URL?, configURL: URL = ServerConfig.fileURL, stopGracePeriod: Duration = .seconds(5)) {
        self.executableURL = executableURL
        self.configURL = configURL
        self.stopGracePeriod = stopGracePeriod
        loadConfig()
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

    /// Writing the port updates the config file and restarts the server on it.
    public var port: Int {
        get { config.port }
        set {
            guard newValue != config.port else { return }
            updateConfig { $0.port = newValue }
        }
    }

    /// True when the configured model file is missing, as on first launch.
    public var needsModel: Bool {
        !FileManager.default.fileExists(atPath: config.modelPath)
    }

    /// Points the config at a downloaded release and restarts the server on it.
    public func useModel(_ release: ModelRelease, root: URL = ModelRelease.modelsRoot) {
        updateConfig { release.apply(to: &$0, root: root) }
    }

    /// Changes the config file and restarts. The file is reread first, so edits made since launch are kept,
    /// and an unreadable file is left alone.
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
        guard !PortProbe.isInUse(port: config.port) else {
            state = .failed("Port \(config.port) is in use")
            return
        }

        var runConfig = config
        if let mmproj = runConfig.mmprojPath, !FileManager.default.fileExists(atPath: mmproj) {
            runConfig.mmprojPath = nil
        }

        let log: FileHandle
        do {
            log = try Self.openLog()
        } catch {
            state = .failed("Could not open log: \(error.localizedDescription)")
            return
        }

        let child = Process()
        child.executableURL = executableURL
        child.arguments = runConfig.serverArguments
        // A file, not a pipe: an unread pipe fills up and stalls the server.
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
        state = .loading
        pollHealth(images: runConfig.mmprojPath != nil)
    }

    /// Stops the child and waits for it, so quitting never leaves the port taken. A server that ignores SIGTERM
    /// for the grace period is killed, so a stop never hangs the app.
    public func stop() {
        healthTask?.cancel()
        healthTask = nil
        guard let process else { return }
        // Cleared first, so the exit callback sees a stop it asked for, not a crash.
        self.process = nil
        process.terminate()
        let deadline = ContinuousClock.now + stopGracePeriod
        while process.isRunning, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
        state = .stopped
    }

    /// Rereads the config file, so hand edits apply without quitting.
    public func restart() {
        stop()
        loadConfig()
        start()
    }

    private func childExited(pid: Int32, status: Int32) {
        // Ignore a stopped server: its callback can arrive after a new one started.
        guard let process, process.processIdentifier == pid else { return }
        healthTask?.cancel()
        healthTask = nil
        self.process = nil
        state = .failed("Server stopped (exit \(status)), see log")
    }

    private func pollHealth(images: Bool) {
        let url = config.healthURL
        healthTask = Task { [weak self] in
            // A 5 GB model loads in seconds; allow 360 polls (3 to 9 minutes) for a cold disk.
            for _ in 0..<360 {
                if Task.isCancelled { return }
                if await Self.isHealthy(url) {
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

    private static func openLog() throws -> FileHandle {
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let path = logURL.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: logURL)
        try handle.seekToEnd()
        return handle
    }
}
