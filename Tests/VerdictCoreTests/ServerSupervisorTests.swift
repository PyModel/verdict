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

    private func temporaryConfigURL() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "config.json")
    }
}
