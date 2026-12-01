import Darwin
import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct LlamaServerRuntimeTests {
    private static let keyFile = URL(filePath: "/tmp/verdict/api-key")

    @Test func argumentsReflectLoopbackNetworkProjectorAndKVCache() throws {
        let port = try #require(ServerPort(rawValue: 9001))
        let base = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: "/p.gguf", networkAuth: .apiKey)
        let baseArgs = try LlamaServerArguments.build(for: base, secretFile: Self.keyFile)
        #expect(value(after: "--host", in: baseArgs) == "127.0.0.1")
        #expect(value(after: "--port", in: baseArgs) == "9001")
        #expect(value(after: "--model", in: baseArgs) == "/m.gguf")
        #expect(value(after: "--mmproj", in: baseArgs) == "/p.gguf")
        #expect(value(after: "--batch-size", in: baseArgs) == value(after: "--ubatch-size", in: baseArgs))
        #expect(!baseArgs.contains("--api-key-file"))
        #expect(!baseArgs.contains("--cache-type-k"))

        let shared = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: nil, kvCacheType: .q8_0, shareOnNetwork: true, networkAuth: .apiKey)
        let sharedArgs = try LlamaServerArguments.build(for: shared, secretFile: Self.keyFile)
        #expect(value(after: "--host", in: sharedArgs) == "0.0.0.0")
        #expect(value(after: "--api-key-file", in: sharedArgs) == "/tmp/verdict/api-key")
        #expect(value(after: "--flash-attn", in: sharedArgs) == "on")
        #expect(value(after: "--cache-type-k", in: sharedArgs) == "q8_0")
        #expect(value(after: "--cache-type-v", in: sharedArgs) == "q8_0")
        #expect(!sharedArgs.contains("--mmproj"))

        let open = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .none)
        #expect(try !LlamaServerArguments.build(for: open, secretFile: Self.keyFile).contains("--api-key-file"))
    }

    @Test func idleSleepBecomesTheServerSleepTimerAndNeverIsLeftOut() throws {
        let sleepy = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, idleSleepMinutes: 15)
        #expect(value(after: "--sleep-idle-seconds", in: try LlamaServerArguments.build(for: sleepy, secretFile: nil)) == "900")
        let awake = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, idleSleepMinutes: 0)
        #expect(try !LlamaServerArguments.build(for: awake, secretFile: nil).contains("--sleep-idle-seconds"))
    }

    @Test func aSharedServerWithSignInNeverStartsWithoutItsSecret() throws {
        for auth in [NetworkAuth.apiKey, .password] {
            let config = ServerConfig(port: .default, modelPath: "/m.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: auth)
            #expect(throws: InferenceLaunchError.missingNetworkSecret) {
                try LlamaServerArguments.build(for: config, secretFile: nil)
            }
        }
    }

    @Test func posixPortProbeSeesListenerAndNotClosedPort() throws {
        let (fd, port) = try Self.listen()
        #expect(POSIXPortProbe.hasListener(onLoopbackPort: port))
        close(fd)
        #expect(!POSIXPortProbe.hasListener(onLoopbackPort: port))
    }

    @Test func pidFileIsOnlyRemovedByTheProcessItRecords() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = ServerPIDFile(url: folder.appending(path: "server.pid"))
        try pidFile.record(4242)

        pidFile.remove(ifRecording: 1111)
        #expect(pidFile.recordedPID() == 4242)

        pidFile.remove(ifRecording: 4242)
        #expect(pidFile.recordedPID() == nil)
    }

    @Test func aMovedOrUpdatedAppStillRecognisesItsOwnServer() {
        let installed = URL(filePath: "/Applications/Verdict.app/Contents/MacOS/llama-server")
        #expect(ProcessInspector.isSameServerBinary(runningAt: "/Users/me/Downloads/Verdict.app/Contents/MacOS/llama-server", as: installed))
        #expect(!ProcessInspector.isSameServerBinary(runningAt: "/opt/homebrew/bin/llama-server", as: installed))
        #expect(!ProcessInspector.isSameServerBinary(runningAt: "/Applications/Other.app/Contents/MacOS/llama-server", as: installed))

        let unbundled = URL(filePath: "/tmp/build/llama-server")
        #expect(ProcessInspector.isSameServerBinary(runningAt: "/tmp/build/llama-server", as: unbundled))
        #expect(!ProcessInspector.isSameServerBinary(runningAt: "/elsewhere/llama-server", as: unbundled))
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
        let config = ServerConfig(port: try Self.freePort(), modelPath: model.path(percentEncoded: false), mmprojPath: nil)
        let launched = try runtime.start(config: config, secretFile: nil, stopGracePeriod: .milliseconds(200)) { _ in }
        let managed = try #require(launched.process as? LlamaManagedProcess)
        let pid = managed.processIdentifier

        #expect(FileManager.default.fileExists(atPath: logFile.path(percentEncoded: false)))
        #expect(ServerPIDFile(url: pidFile).recordedPID() == pid)

        managed.stopSynchronously(gracePeriod: .milliseconds(250))

        #expect(kill(pid, 0) != 0)
        #expect(!FileManager.default.fileExists(atPath: pidFile.path(percentEncoded: false)))
    }

    @Test(.timeLimit(.minutes(1))) func reclaimingAnOrphanedServerFreesItsPortForTheNextLaunch() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try compileListener(named: "llama-server", in: folder)
        let port = try Self.freePort()
        let orphanPID = try await launchOrphan(server, arguments: [String(port.rawValue)])
        defer { kill(orphanPID, SIGKILL) }
        var polls = 0
        while !POSIXPortProbe.hasListener(onLoopbackPort: port), polls < 500 {
            try await Task.sleep(for: .milliseconds(10))
            polls += 1
        }
        try #require(POSIXPortProbe.hasListener(onLoopbackPort: port))
        let pidFile = folder.appending(path: "server.pid")
        try ServerPIDFile(url: pidFile).record(orphanPID)
        let model = folder.appending(path: "model.gguf")
        try Data().write(to: model)

        let runtime = LlamaServerRuntime(executableURL: server, pidFileURL: pidFile, logURL: folder.appending(path: "server.log"))
        let config = ServerConfig(port: port, modelPath: model.path(percentEncoded: false), mmprojPath: nil)
        #expect(runtime.hasLeftoverServer())
        #expect(throws: InferenceLaunchError.portInUse(port)) {
            try runtime.start(config: config, secretFile: nil, stopGracePeriod: .seconds(2)) { _ in }
        }

        await runtime.reclaimLeftoverServer(gracePeriod: .seconds(2))
        #expect(!runtime.hasLeftoverServer())
        let launched = try runtime.start(config: config, secretFile: nil, stopGracePeriod: .seconds(2)) { _ in }
        launched.process.stopSynchronously(gracePeriod: .milliseconds(200))

        #expect(kill(orphanPID, 0) != 0)
    }

    @Test func runtimeRefusesAPortHeldByAnotherApp() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (fd, port) = try Self.listen()
        defer { close(fd) }
        let runtime = LlamaServerRuntime(
            executableURL: URL(filePath: "/usr/bin/true"),
            pidFileURL: folder.appending(path: "server.pid"),
            logURL: folder.appending(path: "server.log")
        )
        let config = ServerConfig(port: port, modelPath: "/m.gguf", mmprojPath: nil)
        #expect(throws: InferenceLaunchError.portInUse(port)) {
            try runtime.start(config: config, secretFile: nil, stopGracePeriod: .milliseconds(50)) { _ in }
        }
    }

    @Test(.timeLimit(.minutes(1))) func leftoverReclaimStopsOnlyOrphanedOwnedServers() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try signedCopy(of: URL(filePath: "/bin/sleep"), named: "llama-server", in: folder)
        let pidFile = ServerPIDFile(url: folder.appending(path: "server.pid"))

        let orphanPID = try await launchOrphan(server, arguments: ["30"])
        try pidFile.record(orphanPID)
        pidFile.reclaimLeftoverServer(executable: server, gracePeriod: .seconds(2))
        #expect(kill(orphanPID, 0) != 0)
        #expect(pidFile.recordedPID() == nil)

        let owned = try Process.run(server, arguments: ["30"])
        defer {
            owned.terminate()
            owned.waitUntilExit()
        }
        try pidFile.record(owned.processIdentifier)
        pidFile.reclaimLeftoverServer(executable: server, gracePeriod: .milliseconds(100))
        #expect(owned.isRunning)
        #expect(pidFile.recordedPID() == owned.processIdentifier)

        let foreign = try Process.run(URL(filePath: "/bin/sleep"), arguments: ["30"])
        defer {
            foreign.terminate()
            foreign.waitUntilExit()
        }
        try pidFile.record(foreign.processIdentifier)
        pidFile.reclaimLeftoverServer(executable: folder.appending(path: "other-server"), gracePeriod: .milliseconds(100))
        #expect(foreign.isRunning)
        #expect(pidFile.recordedPID() == nil)
    }

    private func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    private func signedCopy(of tool: URL, named name: String, in folder: URL) throws -> URL {
        let server = folder.appending(path: name)
        try FileManager.default.copyItem(at: tool, to: server)
        let codesign = try Process.run(URL(filePath: "/usr/bin/codesign"), arguments: ["--force", "--sign", "-", server.path(percentEncoded: false)])
        codesign.waitUntilExit()
        try #require(codesign.terminationStatus == 0)
        return server
    }

    private func compileListener(named name: String, in folder: URL) throws -> URL {
        let source = folder.appending(path: "listener.c")
        let binary = folder.appending(path: name)
        try Data("""
        #include <arpa/inet.h>
        #include <stdlib.h>
        #include <sys/socket.h>
        #include <unistd.h>
        int main(int argc, char **argv) {
            int fd = socket(AF_INET, SOCK_STREAM, 0);
            int on = 1;
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
            struct sockaddr_in address = {0};
            address.sin_family = AF_INET;
            address.sin_port = htons(atoi(argv[1]));
            address.sin_addr.s_addr = inet_addr("127.0.0.1");
            if (bind(fd, (struct sockaddr *)&address, sizeof address) != 0 || listen(fd, 64) != 0) return 1;
            for (;;) pause();
        }
        """.utf8).write(to: source)
        let clang = try Process.run(URL(filePath: "/usr/bin/clang"), arguments: ["-o", binary.path(percentEncoded: false), source.path(percentEncoded: false)])
        clang.waitUntilExit()
        try #require(clang.terminationStatus == 0)
        return binary
    }

    private static func listen() throws -> (Int32, ServerPort) {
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
                bind(fd, pointer, length) == 0 && Darwin.listen(fd, 1) == 0 && getsockname(fd, pointer, &length) == 0
            }
        }
        try #require(bound)
        let port = try #require(ServerPort(rawValue: Int(UInt16(bigEndian: address.sin_port))))
        return (fd, port)
    }

    private static func freePort() throws -> ServerPort {
        let free = (20_000..<40_000).shuffled().prefix(200).lazy
            .compactMap(ServerPort.init(rawValue:))
            .first { !POSIXPortProbe.hasListener(onLoopbackPort: $0) && canBindIPv4(to: $0) }
        return try #require(free, "no port below the ephemeral range is free on 127.0.0.1 and ::1")
    }

    private static func canBindIPv4(to port: ServerPort) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(UInt16(port.rawValue).bigEndian)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        } == 0
    }

    private func launchOrphan(_ executable: URL, arguments: [String]) async throws -> pid_t {
        let output = Pipe()
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "\"$0\" \"$@\" >/dev/null 2>&1 & echo $!", executable.path(percentEncoded: false)] + arguments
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

    @Test(arguments: [
        (200, #"{"status":"ok"}"#, ServerHealth.ready),
        (200, #"{"status":"ok","sleeping":false}"#, ServerHealth.ready),
        (200, #"{"status":"ok","sleeping":true}"#, ServerHealth.asleep),
        (200, "not json", ServerHealth.unexpected("an unreadable health reply")),
        (503, #"{"error":{"message":"Loading model"}}"#, ServerHealth.loading),
        (500, "", ServerHealth.unexpected("HTTP 500")),
    ])
    func healthClassifiesTheServerReply(status: Int, body: String, expected: ServerHealth) async {
        let (session, url) = StubProtocol.session(replying: status, body: body)
        let runtime = LlamaServerRuntime(executableURL: nil, pidFileURL: URL(filePath: "/unused.pid"), logURL: URL(filePath: "/unused.log"), session: session)
        #expect(await runtime.health(at: url) == expected)
    }

    @Test func healthOfAClosedPortIsUnreachable() async throws {
        let port = try Self.freePort()
        let runtime = LlamaServerRuntime(executableURL: nil, pidFileURL: URL(filePath: "/unused.pid"), logURL: URL(filePath: "/unused.log"))
        let url = try #require(URL(string: "http://127.0.0.1:\(port.rawValue)/health"))
        #expect(await runtime.health(at: url) == .unreachable)
    }

    @Test func aListenerOnlyOnIPv6LoopbackCountsAsBusy() throws {
        let fd = socket(AF_INET6, SOCK_STREAM, 0)
        try #require(fd >= 0)
        defer { close(fd) }
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_addr = in6addr_loopback
        var on: Int32 = 1
        setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &on, socklen_t(MemoryLayout<Int32>.size))
        let candidates = (20_000..<40_000).shuffled().prefix(50)
        let chosen = candidates.first { candidate in
            address.sin6_port = in_port_t(UInt16(candidate).bigEndian)
            return withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
            } == 0
        }
        let port = try #require(chosen.flatMap(ServerPort.init(rawValue:)), "no free IPv6 port below the ephemeral range")
        try #require(Darwin.listen(fd, 1) == 0)

        #expect(POSIXPortProbe.hasListener(onLoopbackPort: port))
    }
}
