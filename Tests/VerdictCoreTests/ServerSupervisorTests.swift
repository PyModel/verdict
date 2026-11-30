import Foundation
import Testing
@testable import VerdictCore

@MainActor
struct ServerSupervisorTests {
    @Test func changingThePortKeepsEditsMadeToTheFile() throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try ServerConfig.defaultValue.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)

        var edited = try ServerConfig.loadOrCreate(at: url)
        edited.contextSize = 4096
        try edited.save(to: url)

        supervisor.port = 9200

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

    @Test func usingAModelPointsTheConfigAtItAndKeepsEdits() throws {
        let url = try temporaryConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var edited = ServerConfig(modelPath: "/missing.gguf", mmprojPath: nil, modelAlias: "old", contextSize: 4096)
        try edited.save(to: url)
        let supervisor = ServerSupervisor(executableURL: nil, configURL: url)
        #expect(supervisor.needsModel)

        let root = URL(filePath: "/models")
        supervisor.useModel(.deciderFlash, root: root)

        ModelRelease.deciderFlash.apply(to: &edited, root: root)
        #expect(try ServerConfig.loadOrCreate(at: url) == edited)
        #expect(supervisor.config.contextSize == 4096)
    }

    @Test func stopKillsAServerThatIgnoresSIGTERM() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appending(path: "pid")
        let server = folder.appending(path: "stubborn-server")
        let script = "#!/bin/sh\necho $$ > '\(pidFile.path(percentEncoded: false))'\ntrap '' TERM\nwhile :; do sleep 0.1; done\n"
        try Data(script.utf8).write(to: server)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: server.path(percentEncoded: false))
        let configURL = folder.appending(path: "config.json")
        // The script stands in for the model file too; it only has to exist.
        try ServerConfig(port: try freePort(), modelPath: server.path(percentEncoded: false), mmprojPath: nil).save(to: configURL)

        let supervisor = ServerSupervisor(executableURL: server, configURL: configURL, stopGracePeriod: .milliseconds(300))
        supervisor.start()
        #expect(supervisor.state == .loading)
        let pid = try await waitForPID(in: pidFile)

        let started = ContinuousClock.now
        supervisor.stop()

        #expect(ContinuousClock.now - started < .seconds(3))
        #expect(kill(pid, 0) != 0)
        #expect(supervisor.state == .stopped)
    }

    @Test func stopReturnsAsSoonAsAWellBehavedServerExits() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appending(path: "pid")
        let server = folder.appending(path: "polite-server")
        let script = "#!/bin/sh\necho $$ > '\(pidFile.path(percentEncoded: false))'\nwhile :; do sleep 0.1; done\n"
        try Data(script.utf8).write(to: server)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: server.path(percentEncoded: false))
        let configURL = folder.appending(path: "config.json")
        try ServerConfig(port: try freePort(), modelPath: server.path(percentEncoded: false), mmprojPath: nil).save(to: configURL)

        let supervisor = ServerSupervisor(executableURL: server, configURL: configURL, stopGracePeriod: .seconds(5))
        supervisor.start()
        let pid = try await waitForPID(in: pidFile)

        let started = ContinuousClock.now
        supervisor.stop()

        #expect(ContinuousClock.now - started < .seconds(2))
        #expect(kill(pid, 0) != 0)
    }

    private func waitForPID(in file: URL) async throws -> pid_t {
        for _ in 0..<100 {
            if let text = try? String(contentsOf: file, encoding: .utf8),
               let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return pid
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("the stub server never wrote its pid")
        throw CancellationError()
    }

    /// A port the kernel just handed out, so nothing else is listening on it.
    private func freePort() throws -> Int {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, length) }
        }
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        return Int(UInt16(bigEndian: address.sin_port))
    }

    private func temporaryConfigURL() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "config.json")
    }
}
