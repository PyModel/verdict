import Darwin
import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct LlamaServerRuntimeTests {
    private static let keyFile = URL(filePath: "/tmp/verdict/api-key")

    @Test func argumentsReflectLoopbackNetworkProjectorAndKVCache() throws {
        let port = try #require(ServerPort(rawValue: 9001))
        let base = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: "/p.gguf")
        let baseArgs = LlamaServerArguments.build(for: base, secretFile: Self.keyFile)
        #expect(value(after: "--host", in: baseArgs) == "127.0.0.1")
        #expect(value(after: "--port", in: baseArgs) == "9001")
        #expect(value(after: "--model", in: baseArgs) == "/m.gguf")
        #expect(value(after: "--mmproj", in: baseArgs) == "/p.gguf")
        #expect(value(after: "--batch-size", in: baseArgs) == value(after: "--ubatch-size", in: baseArgs))
        #expect(!baseArgs.contains("--api-key-file"))
        #expect(!baseArgs.contains("--cache-type-k"))

        let shared = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: nil, kvCacheType: .q8_0, shareOnNetwork: true, networkAuth: .apiKey)
        let sharedArgs = LlamaServerArguments.build(for: shared, secretFile: Self.keyFile)
        #expect(value(after: "--host", in: sharedArgs) == "0.0.0.0")
        #expect(value(after: "--api-key-file", in: sharedArgs) == "/tmp/verdict/api-key")
        #expect(value(after: "--flash-attn", in: sharedArgs) == "on")
        #expect(value(after: "--cache-type-k", in: sharedArgs) == "q8_0")
        #expect(value(after: "--cache-type-v", in: sharedArgs) == "q8_0")
        #expect(!sharedArgs.contains("--mmproj"))
    }

    @Test func posixPortProbeSeesListenerAndNotClosedPort() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)

        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer in
                bind(fd, pointer, length) == 0 && listen(fd, 1) == 0 && getsockname(fd, pointer, &length) == 0
            }
        }
        try #require(bound)
        let port = Int(UInt16(bigEndian: address.sin_port))

        #expect(POSIXPortProbe.hasListener(onLoopbackPort: port))
        close(fd)
        #expect(!POSIXPortProbe.hasListener(onLoopbackPort: port))
    }

    @Test func logFileRotatorRotatesPastLimitAndKeepsSmaller() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = folder.appending(path: "server.log")
        let rotated = folder.appending(path: "server.log.1")

        try Data(repeating: 65, count: 50).write(to: log)
        #expect(LogFileRotator.rotate(at: log, beyond: 50) == nil)
        #expect(!FileManager.default.fileExists(atPath: rotated.path(percentEncoded: false)))

        try Data(repeating: 65, count: 51).write(to: log)
        #expect(LogFileRotator.rotate(at: log, beyond: 50) == nil)
        #expect(try Data(contentsOf: rotated).count == 51)
        #expect(!FileManager.default.fileExists(atPath: log.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func runtimeLaunchesStubAndKillsProcessIgnoringSIGTERM() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appending(path: "stub-server")
        let pidFile = folder.appending(path: "server.pid")
        let logFile = folder.appending(path: "server.log")
        let model = folder.appending(path: "model.gguf")
        try Data("#!/bin/sh\ntrap '' TERM\nwhile :; do sleep 0.1; done\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path(percentEncoded: false))
        try Data().write(to: model)

        let runtime = LlamaServerRuntime(executableURL: script, pidFileURL: pidFile, logURL: logFile)
        let config = ServerConfig(port: .default, modelPath: model.path(percentEncoded: false), mmprojPath: nil)
        let launched = try runtime.start(config: config, secretFile: nil, stopGracePeriod: .milliseconds(200)) { _ in }
        let managed = try #require(launched.process as? LlamaManagedProcess)
        let pid = managed.processIdentifier

        #expect(FileManager.default.fileExists(atPath: logFile.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))

        managed.stopSynchronously(gracePeriod: .milliseconds(250))

        #expect(kill(pid, 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func processInspectorStopsOnlyOrphanedOwnedServer() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try copyOfSleep(in: folder)

        let orphanPID = try await launchOrphan(server)
        let pidFile = folder.appending(path: "server.pid")
        try Data("\(orphanPID)\n".utf8).write(to: pidFile)
        ProcessInspector.stopLeftoverServer(recordedIn: pidFile, executable: server, gracePeriod: .seconds(2))
        var polls = 0
        while kill(orphanPID, 0) == 0, polls < 200 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }
        #expect(kill(orphanPID, 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))

        let owned = try Process.run(server, arguments: ["30"])
        defer {
            owned.terminate()
            owned.waitUntilExit()
        }
        try Data("\(owned.processIdentifier)\n".utf8).write(to: pidFile)
        ProcessInspector.stopLeftoverServer(recordedIn: pidFile, executable: server, gracePeriod: .milliseconds(100))
        #expect(owned.isRunning)
        #expect(FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))

        let foreign = try Process.run(URL(filePath: "/bin/sleep"), arguments: ["30"])
        defer {
            foreign.terminate()
            foreign.waitUntilExit()
        }
        try Data("\(foreign.processIdentifier)\n".utf8).write(to: pidFile)
        ProcessInspector.stopLeftoverServer(recordedIn: pidFile, executable: folder.appending(path: "other-server"), gracePeriod: .milliseconds(100))
        #expect(foreign.isRunning)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    private func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    private func copyOfSleep(in folder: URL) throws -> URL {
        let server = folder.appending(path: "llama-server")
        try FileManager.default.copyItem(at: URL(filePath: "/bin/sleep"), to: server)
        let codesign = try Process.run(URL(filePath: "/usr/bin/codesign"), arguments: ["--force", "--sign", "-", server.path(percentEncoded: false)])
        codesign.waitUntilExit()
        try #require(codesign.terminationStatus == 0)
        let probe = try Process.run(server, arguments: ["0"])
        probe.waitUntilExit()
        try #require(probe.terminationStatus == 0)
        return server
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
        let path = executable.resolvingSymlinksInPath().path(percentEncoded: false)
        var polls = 0
        while !(ProcessInspector.parentPID(of: pid) == 1 && ProcessInspector.executablePath(of: pid) == path), polls < 500 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }
        try #require(ProcessInspector.parentPID(of: pid) == 1 && ProcessInspector.executablePath(of: pid) == path)
        return pid
    }
}
