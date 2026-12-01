import Darwin
import Foundation
import VerdictDomain

final class LlamaManagedProcess: ManagedProcess {
    let processIdentifier: pid_t
    private let process: Process
    private let pidFile: ServerPIDFile

    init(process: Process, pidFile: ServerPIDFile) {
        self.process = process
        self.processIdentifier = process.processIdentifier
        self.pidFile = pidFile
    }

    public var memoryBytes: UInt64? {
        guard process.isRunning else { return nil }
        return ProcessInspector.physicalMemoryBytes(of: processIdentifier)
    }

    public func stopSynchronously(gracePeriod: Duration) {
        ProcessInspector.terminate(processIdentifier, gracePeriod: gracePeriod) { process.isRunning }
        process.waitUntilExit()
        pidFile.remove(ifRecording: processIdentifier)
    }

    public func stop(gracePeriod: Duration) async {
        process.terminate()
        if await !exited(within: gracePeriod), !Task.isCancelled {
            kill(processIdentifier, SIGKILL)
            _ = await exited(within: .seconds(5))
        }
        guard !Task.isCancelled else { return }
        pidFile.remove(ifRecording: processIdentifier)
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
    private let pidFile: ServerPIDFile
    private let logURL: URL
    private let requestLogURL: URL?
    private let session: URLSession

    static let requestLogVariable = "VERDICT_REQUEST_LOG"

    public init(executableURL: URL?, pidFileURL: URL, logURL: URL, requestLogURL: URL? = nil, session: URLSession = .shared) {
        self.executableURL = executableURL
        self.pidFile = ServerPIDFile(url: pidFileURL)
        self.logURL = logURL
        self.requestLogURL = requestLogURL
        self.session = session
    }

    public func hasListener(onLoopbackPort port: ServerPort) -> Bool {
        POSIXPortProbe.hasListener(onLoopbackPort: port)
    }

    public func hasLeftoverServer() -> Bool {
        pidFile.recordedPID() != nil
    }

    public func reclaimLeftoverServer(gracePeriod: Duration) async {
        guard let executableURL else { return }
        await Self.reclaim(pidFile, executable: executableURL, gracePeriod: gracePeriod)
    }

    @concurrent
    private static func reclaim(_ pidFile: ServerPIDFile, executable: URL, gracePeriod: Duration) async {
        pidFile.reclaimLeftoverServer(executable: executable, gracePeriod: gracePeriod)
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
        guard !POSIXPortProbe.hasListener(onLoopbackPort: config.port) else {
            throw InferenceLaunchError.portInUse(config.port)
        }

        var runConfig = config
        if let mmproj = runConfig.mmprojPath, !FileManager.default.fileExists(atPath: mmproj) {
            runConfig.mmprojPath = nil
        }
        let arguments = try LlamaServerArguments.build(for: runConfig, secretFile: secretFile)

        let log: FileHandle
        do {
            log = try LogFileRotator.open(at: logURL)
        } catch {
            throw InferenceLaunchError.logUnavailable(error.localizedDescription)
        }
        do {
            try pidFile.prepareDirectory()
        } catch {
            throw InferenceLaunchError.pidUnrecorded(error.localizedDescription)
        }

        let child = Process()
        child.executableURL = executableURL
        child.arguments = arguments
        child.standardOutput = log
        child.standardError = log
        child.environment = environment()
        let pidFile = pidFile
        child.terminationHandler = { finished in
            pidFile.remove(ifRecording: finished.processIdentifier)
            onExit(finished.terminationStatus)
        }

        do {
            try child.run()
        } catch {
            throw InferenceLaunchError.launchFailed(error.localizedDescription)
        }

        let managed = LlamaManagedProcess(process: child, pidFile: pidFile)
        do {
            try pidFile.record(child.processIdentifier)
        } catch {
            managed.stopSynchronously(gracePeriod: stopGracePeriod)
            throw InferenceLaunchError.pidUnrecorded(error.localizedDescription)
        }
        return ServerLaunchResult(process: managed, imagesEnabled: runConfig.mmprojPath != nil)
    }

    func environment(base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var environment = base
        environment[Self.requestLogVariable] = nil
        guard let requestLogURL else { return environment }
        environment[Self.requestLogVariable] = requestLogURL.path(percentEncoded: false)
        return environment
    }

    private struct HealthPayload: Decodable {
        let status: String
        let sleeping: Bool?
    }

    public func health(at url: URL) async -> ServerHealth {
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            return .unreachable
        }
        guard let status = (response as? HTTPURLResponse)?.statusCode else {
            return .unexpected("a reply that is not HTTP")
        }
        switch status {
        case 200:
            let payload = try? JSONDecoder().decode(HealthPayload.self, from: data)
            guard let payload, payload.status == "ok" else { return .unexpected("an unreadable health reply") }
            return payload.sleeping == true ? .asleep : .ready
        case 503:
            return .loading
        default:
            return .unexpected("HTTP \(status)")
        }
    }
}
