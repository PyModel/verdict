import Darwin
import Foundation
import VerdictDomain

public final class LlamaManagedProcess: ManagedProcess, @unchecked Sendable {
    public let processIdentifier: pid_t
    private let process: Process
    private let pidFileURL: URL

    init(process: Process, pidFileURL: URL) {
        self.process = process
        self.processIdentifier = process.processIdentifier
        self.pidFileURL = pidFileURL
    }

    public var memoryBytes: UInt64? {
        guard process.isRunning else { return nil }
        return ProcessInspector.physicalMemoryBytes(of: processIdentifier)
    }

    public func stopSynchronously(gracePeriod: Duration) {
        process.terminate()
        let deadline = ContinuousClock.now + gracePeriod
        while process.isRunning, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            kill(processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    public func stop(gracePeriod: Duration) async {
        process.terminate()
        if await !exited(within: gracePeriod), !Task.isCancelled {
            kill(processIdentifier, SIGKILL)
            _ = await exited(within: .seconds(5))
        }
        guard !Task.isCancelled else { return }
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    private func exited(within limit: Duration) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while process.isRunning, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return !process.isRunning
    }
}

public struct LlamaServerRuntime: InferenceRuntime {
    public let executableURL: URL?
    public let pidFileURL: URL
    public let logURL: URL
    private let session: URLSession

    public init(
        executableURL: URL?,
        pidFileURL: URL = AppPaths.standard.pidFileURL,
        logURL: URL = AppPaths.standard.serverLogURL,
        session: URLSession = .shared
    ) {
        self.executableURL = executableURL
        self.pidFileURL = pidFileURL
        self.logURL = logURL
        self.session = session
    }

    public var isExecutableAvailable: Bool {
        executableURL != nil
    }

    public func hasListener(onLoopbackPort port: ServerPort) -> Bool {
        POSIXPortProbe.hasListener(onLoopbackPort: port)
    }

    public func start(
        config: ServerConfig,
        secretFile: URL?,
        stopGracePeriod: Duration,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> ServerLaunchResult {
        guard let executableURL else {
            throw InferenceLaunchError.executableMissing
        }
        ProcessInspector.stopLeftoverServer(recordedIn: pidFileURL, executable: executableURL, gracePeriod: stopGracePeriod)

        var runConfig = config
        if let mmproj = runConfig.mmprojPath, !FileManager.default.fileExists(atPath: mmproj) {
            runConfig.mmprojPath = nil
        }

        let log: FileHandle
        do {
            log = try LogFileRotator.open(at: logURL)
        } catch {
            throw InferenceLaunchError.logUnavailable(error.localizedDescription)
        }

        let child = Process()
        child.executableURL = executableURL
        child.arguments = LlamaServerArguments.build(for: runConfig, secretFile: secretFile)
        child.standardOutput = log
        child.standardError = log
        let pidURL = pidFileURL
        child.terminationHandler = { finished in
            try? FileManager.default.removeItem(at: pidURL)
            onExit(finished.terminationStatus)
        }

        do {
            try child.run()
        } catch {
            throw InferenceLaunchError.launchFailed(error.localizedDescription)
        }

        try? FileManager.default.createDirectory(at: pidFileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("\(child.processIdentifier)\n".utf8).write(to: pidFileURL, options: .atomic)

        let managed = LlamaManagedProcess(process: child, pidFileURL: pidFileURL)
        return ServerLaunchResult(process: managed, imagesEnabled: runConfig.mmprojPath != nil)
    }

    private struct HealthPayload: Decodable {
        let status: String
    }

    public func isHealthy(at url: URL) async -> Bool {
        var request = URLRequest(url: url)
        request.timeoutInterval = 1
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let health = try? JSONDecoder().decode(HealthPayload.self, from: data)
        else { return false }
        return health.status == "ok"
    }
}
