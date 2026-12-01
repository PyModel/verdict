import Foundation
import Testing
@testable import VerdictCore

@MainActor
struct ServerSupervisorTests {
    @Test func changingThePortKeepsEditsMadeToTheFile() async throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try ServerConfig.defaultValue.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)

        var edited = try ServerConfig.loadOrCreate(at: url)
        edited.contextSize = 4096
        try edited.save(to: url)

        supervisor.port = 9200
        await supervisor.waitForPendingRestart()

        let saved = try ServerConfig.loadOrCreate(at: url)
        #expect(saved.port == 9200)
        #expect(saved.contextSize == 4096)
        #expect(supervisor.config == saved)
    }

    @Test func changingThePortLeavesAnUnreadableFileAlone() throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try ServerConfig.defaultValue.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)

        try Data("not json".utf8).write(to: url)
        supervisor.port = 9200

        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
        guard case .failed = supervisor.state else {
            Issue.record("expected a failed state, got \(supervisor.state)")
            return
        }
    }

    @Test func missingServerBinaryIsReportedNotCrashed() throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)

        supervisor.start()

        #expect(supervisor.state == .failed("llama-server is missing from the app bundle"))
    }

    @Test func usingAModelPointsTheConfigAtItAndKeepsEdits() async throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var edited = ServerConfig(modelPath: "/missing.gguf", mmprojPath: nil, modelAlias: "old", contextSize: 4096)
        try edited.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)
        #expect(supervisor.needsModel)

        let root = URL(filePath: "/models")
        supervisor.useModel(.deciderFlash, root: root)
        await supervisor.waitForPendingRestart()

        ModelRelease.deciderFlash.apply(to: &edited, root: root)
        #expect(try ServerConfig.loadOrCreate(at: url) == edited)
        #expect(supervisor.config.contextSize == 4096)
    }

    @Test func switchingTo27BWithRuntimeDefaultsTunesContextAndKVCache() async throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try ServerConfig.defaultValue.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)

        let root = URL(filePath: "/models")
        supervisor.useModel(.decider27BQ4, root: root, applyRuntimeDefaults: true, physicalMemory: 32 * ModelRelease.gibibyte)
        await supervisor.waitForPendingRestart()

        let saved = try ServerConfig.loadOrCreate(at: url)
        #expect(saved.modelAlias == "pplx-decider-v1.3")
        #expect(saved.contextSize == 16_384)
        #expect(saved.parallelSlots == 1)
        #expect(saved.batchSize == 16_384)
        #expect(saved.kvCacheType == .q8_0)

        supervisor.kvCacheType = .f16
        await supervisor.waitForPendingRestart()
        #expect(try ServerConfig.loadOrCreate(at: url).kvCacheType == nil)
    }

    @Test(.timeLimit(.minutes(1))) func stopKillsAServerThatIgnoresSIGTERM() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder, ignoringSIGTERM: true)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .milliseconds(300))
        supervisor.start()
        #expect(supervisor.state == .loading)
        let pid = try await stub.waitForLaunch(1)
        #expect(supervisor.serverLogURL == stub.log)
        #expect(FileManager.default.fileExists(atPath: stub.log.path(percentEncoded: false)))

        let started = ContinuousClock.now
        supervisor.stop()

        #expect(ContinuousClock.now - started < .seconds(3))
        #expect(kill(pid, 0) != 0)
        #expect(supervisor.state == .stopped)
        #expect(!FileManager.default.fileExists(atPath: supervisor.pidFileURL.path(percentEncoded: false)))
    }

    @Test func theDashboardSendsASecretOnlyWhenNetworkSignInIsOn() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log)

        #expect(supervisor.requestSecretURL == nil)
        supervisor.shareOnNetwork = true
        #expect(supervisor.requestSecretURL == nil)
        supervisor.networkAuth = .apiKey
        #expect(supervisor.requestSecretURL == supervisor.apiKeyURL)
        supervisor.networkAuth = .password
        #expect(supervisor.requestSecretURL == supervisor.passwordURL)
        supervisor.stop()
    }

    @Test(.timeLimit(.minutes(1))) func sharingOnTheNetworkCreatesThePrivateKeyBeforeLaunch() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder)
        var config = try ServerConfig.loadOrCreate(at: stub.config)
        config.shareOnNetwork = true
        config.networkAuth = .apiKey
        try config.save(to: stub.config)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .seconds(2))

        supervisor.start()
        _ = try await stub.waitForLaunch(1)

        #expect(try ServerAPIKey.read(at: supervisor.apiKeyURL).hasPrefix("vk_"))
        #expect(try supervisor.readAPIKey() == ServerAPIKey.read(at: supervisor.apiKeyURL))
        supervisor.stop()
    }

    @Test func copyingAMissingAPIKeySaysHowToGetOne() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let supervisor = ServerSupervisor(executableURL: nil, configURL: folder.appending(path: "config.json"), logURL: folder.appending(path: "server.log"))

        #expect(throws: ServerAPIKey.KeyError.missing) { try supervisor.readAPIKey() }
        #expect(!FileManager.default.fileExists(atPath: supervisor.apiKeyURL.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func passwordAccessWithoutAPasswordRefusesToServeTheNetwork() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder)
        var config = try ServerConfig.loadOrCreate(at: stub.config)
        config.shareOnNetwork = true
        config.networkAuth = .password
        try config.save(to: stub.config)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .seconds(2))

        supervisor.start()

        #expect(supervisor.state == .failed("Set a network password, or turn off network access"))
        #expect(stub.launches().isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func stopReturnsAsSoonAsAWellBehavedServerExits() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .seconds(5))
        supervisor.start()
        let pid = try await stub.waitForLaunch(1)

        let started = ContinuousClock.now
        supervisor.stop()

        #expect(ContinuousClock.now - started < .seconds(2))
        #expect(kill(pid, 0) != 0)
    }

    @Test(.timeLimit(.minutes(1))) func restartReturnsAtOnceWhileAStubbornServerStops() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder, ignoringSIGTERM: true)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .seconds(2))
        supervisor.start()
        let first = try await stub.waitForLaunch(1)

        let started = ContinuousClock.now
        supervisor.restart()
        #expect(ContinuousClock.now - started < .seconds(1))

        await supervisor.waitForPendingRestart()
        let second = try await stub.waitForLaunch(2)
        #expect(second != first)
        #expect(kill(first, 0) != 0)
        #expect(supervisor.state == .loading)

        supervisor.stop()
        #expect(kill(second, 0) != 0)
    }

    @Test(.timeLimit(.minutes(1))) func stopDuringARestartLeavesNoServerRunning() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder, ignoringSIGTERM: true)
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, stopGracePeriod: .seconds(2))
        supervisor.start()
        let first = try await stub.waitForLaunch(1)

        supervisor.restart()
        try await Task.sleep(for: .milliseconds(100))
        supervisor.stop()
        await supervisor.waitForPendingRestart()

        #expect(kill(first, 0) != 0)
        #expect(stub.launches().count == 1)
        #expect(supervisor.state == .stopped)
    }

    @Test(.timeLimit(.minutes(1))) func aCrashingServerIsRestartedThreeTimesThenReported() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stub = try StubServer(in: folder, then: "exit 3")
        let supervisor = ServerSupervisor(executableURL: stub.executable, configURL: stub.config, logURL: stub.log, crashRestartDelay: .milliseconds(10))

        supervisor.start()
        let expected = ServerState.failed("Server stopped (exit 3) after 3 restarts, see log")
        var polls = 0
        while supervisor.state != expected, polls < 500 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }

        #expect(supervisor.state == expected)
        #expect(stub.launches().count == 1 + ServerSupervisor.maxCrashRestarts)
    }

    @Test(.timeLimit(.minutes(1))) func anOrphanedServerFromAForceQuitIsStopped() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try copyOfSleep(in: folder)
        let pid = try await launchOrphan(server)
        let pidFile = folder.appending(path: "server.pid")
        try Data("\(pid)\n".utf8).write(to: pidFile)

        ServerSupervisor.stopLeftoverServer(recordedIn: pidFile, executable: server, gracePeriod: .seconds(2))

        var polls = 0
        while kill(pid, 0) == 0, polls < 200 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }
        #expect(kill(pid, 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func aServerAnotherVerdictStillOwnsIsLeftRunning() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try copyOfSleep(in: folder)
        let owned = try Process.run(server, arguments: ["30"])
        defer {
            owned.terminate()
            owned.waitUntilExit()
        }
        let pidFile = folder.appending(path: "server.pid")
        try Data("\(owned.processIdentifier)\n".utf8).write(to: pidFile)

        ServerSupervisor.stopLeftoverServer(recordedIn: pidFile, executable: server, gracePeriod: .milliseconds(100))

        #expect(owned.isRunning)
        #expect(FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func aRecordedPIDOfAnotherProgramIsLeftRunning() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = try Process.run(URL(filePath: "/bin/sleep"), arguments: ["30"])
        defer {
            other.terminate()
            other.waitUntilExit()
        }
        let pidFile = folder.appending(path: "server.pid")
        try Data("\(other.processIdentifier)\n".utf8).write(to: pidFile)

        ServerSupervisor.stopLeftoverServer(recordedIn: pidFile, executable: folder.appending(path: "llama-server"), gracePeriod: .milliseconds(100))

        #expect(other.isRunning)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    @Test func aLogPastTheLimitIsRotatedAndASmallerOneKept() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = folder.appending(path: "server.log")
        let rotated = folder.appending(path: "server.log.1")

        try Data(repeating: 65, count: 50).write(to: log)
        #expect(ServerSupervisor.rotateLog(at: log, beyond: 50) == nil)
        #expect(!FileManager.default.fileExists(atPath: rotated.path(percentEncoded: false)))

        try Data(repeating: 65, count: 51).write(to: log)
        #expect(ServerSupervisor.rotateLog(at: log, beyond: 50) == nil)
        #expect(try Data(contentsOf: rotated).count == 51)
        #expect(!FileManager.default.fileExists(atPath: log.path(percentEncoded: false)))
    }

    private func temporaryConfigURL() throws -> URL {
        try temporaryFolder().appending(path: "config.json")
    }

    private func copyOfSleep(in folder: URL) throws -> URL {
        let server = folder.appending(path: "llama-server")
        try FileManager.default.copyItem(at: URL(filePath: "/bin/sleep"), to: server)
        try signAdHocSoACopiedPlatformBinaryRuns(server)
        let firstRun = try Process.run(server, arguments: ["0"])
        firstRun.waitUntilExit()
        try #require(firstRun.terminationStatus == 0)
        return server
    }

    private func signAdHocSoACopiedPlatformBinaryRuns(_ binary: URL) throws {
        let codesign = try Process.run(URL(filePath: "/usr/bin/codesign"), arguments: ["--force", "--sign", "-", binary.path(percentEncoded: false)])
        codesign.waitUntilExit()
        try #require(codesign.terminationStatus == 0)
    }

    private func launchOrphan(_ executable: URL) async throws -> pid_t {
        let output = Pipe()
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "\"$0\" 30 >/dev/null 2>&1 & echo $!", executable.path(percentEncoded: false)]
        shell.standardOutput = output
        try shell.run()
        shell.waitUntilExit()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let pid = try #require(pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        var polls = 0
        let path = executable.resolvingSymlinksInPath().path(percentEncoded: false)
        func isExecedOrphan() -> Bool {
            ServerSupervisor.parentPID(of: pid) == 1 && ServerSupervisor.executablePath(of: pid) == path
        }
        while !isExecedOrphan(), polls < 500 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }
        try #require(isExecedOrphan())
        return pid
    }
}

private struct StubServer {
    let executable: URL
    let config: URL
    let log: URL
    private let launchLog: URL

    init(in folder: URL, ignoringSIGTERM: Bool = false, then body: String = "while :; do sleep 0.1; done") throws {
        executable = folder.appending(path: "stub-server")
        config = folder.appending(path: "config.json")
        log = folder.appending(path: "server.log")
        launchLog = folder.appending(path: "launches")
        let model = folder.appending(path: "model.gguf")
        let trap = ignoringSIGTERM ? "trap '' TERM\n" : ""
        let script = "#!/bin/sh\n\(trap)echo $$ >> '\(launchLog.path(percentEncoded: false))'\n\(body)\n"
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path(percentEncoded: false))
        try Data().write(to: model)
        try ServerConfig(port: try Self.freePort(), modelPath: model.path(percentEncoded: false), mmprojPath: nil).save(to: config)
    }

    func launches() -> [pid_t] {
        let text = (try? String(contentsOf: launchLog, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").compactMap { pid_t($0) }
    }

    func waitForLaunch(_ number: Int) async throws -> pid_t {
        for _ in 0..<500 {
            let pids = launches()
            if pids.count >= number { return pids[number - 1] }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("the stub server never reached launch \(number)")
        throw CancellationError()
    }

    private static func freePort() throws -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && getsockname(fd, $0, &length) == 0
            }
        }
        try #require(bound)
        return Int(UInt16(bigEndian: address.sin_port))
    }
}
