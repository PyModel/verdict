import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

@Suite struct FileRequestLogReaderTests {
    private func row(_ time: Int, _ client: String) -> String {
        #"{"time_ms":\#(time),"client":"\#(client)","status":200,"duration_ms":10,"remote":"local","input_tokens":5,"questions":1}"# + "\n"
    }

    @Test func aMissingLogReadsAsNoRequests() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FileRequestLogReader(fileURL: folder.appending(path: "requests.jsonl"))
        let result = try #require(try reader.readRequestsIfChanged(since: nil))
        #expect(result.requests.isEmpty)
        #expect(try reader.readRequestsIfChanged(since: result.stamp) == nil)
    }

    @Test func readsTheRotatedFileFirstAndWaitsForAWholeLastLine() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "requests.jsonl")
        let reader = FileRequestLogReader(fileURL: file)
        try Data(row(1, "codex").utf8).write(to: reader.previousFileURL)
        try Data((row(2, "claude-code") + #"{"time_ms":3,"cli"#).utf8).write(to: file)

        let first = try #require(try reader.readRequestsIfChanged(since: nil))
        #expect(first.requests.map(\.agent) == ["Codex", "Claude Code"])
        #expect(Set(first.requests.map(\.id)).count == 2)
        #expect(try reader.readRequestsIfChanged(since: first.stamp) == nil)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((#"ent":"cursor","status":200}"# + "\n").utf8))
        try handle.close()
        let second = try #require(try reader.readRequestsIfChanged(since: first.stamp))
        #expect(second.requests.map(\.agent) == ["Codex", "Claude Code", "Cursor"])
    }

    @Test func aFullLogMovesAsideBeforeReading() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "requests.jsonl")
        let reader = FileRequestLogReader(fileURL: file, limit: 100)
        try Data((row(1, "codex") + row(2, "codex")).utf8).write(to: file)

        let result = try #require(try reader.readRequestsIfChanged(since: nil))
        #expect(result.requests.count == 2)
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: reader.previousFileURL.path(percentEncoded: false)))
    }

    @Test func clearRemovesBothUsageLogsButNotTheServerLog() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FileRequestLogReader(fileURL: folder.appending(path: "requests.jsonl"))
        let keep = folder.appending(path: "server.log")
        for url in [reader.fileURL, reader.previousFileURL, keep] {
            try Data(row(1, "pi").utf8).write(to: url)
        }
        try reader.clearRequests()
        try reader.clearRequests()
        #expect(try reader.readRequestsIfChanged(since: nil)?.requests == [])
        #expect(try Data(contentsOf: keep) == Data(row(1, "pi").utf8))
    }

    @Test func clearRefusesToRemoveADirectoryAtALogPath() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FileRequestLogReader(fileURL: folder.appending(path: "requests.jsonl"))
        try FileManager.default.createDirectory(at: reader.previousFileURL, withIntermediateDirectories: false)
        try Data(row(1, "pi").utf8).write(to: reader.fileURL)
        #expect(throws: POSIXError.self) { try reader.clearRequests() }
        #expect(try Data(contentsOf: reader.fileURL) == Data(row(1, "pi").utf8))
    }

    @Test func theServerGetsTheRequestLogPathOnlyWhenOneIsSet() {
        let folder = URL(filePath: "/tmp/verdict-runtime")
        let base = ["PATH": "/usr/bin", "VERDICT_REQUEST_LOG": "/elsewhere"]
        let logging = LlamaServerRuntime(executableURL: nil, pidFileURL: folder.appending(path: "pid"), logURL: folder.appending(path: "server.log"), requestLogURL: folder.appending(path: "requests.jsonl"))
        #expect(logging.environment(base: base)["VERDICT_REQUEST_LOG"] == "/tmp/verdict-runtime/requests.jsonl")
        #expect(logging.environment(base: base)["PATH"] == "/usr/bin")
        let quiet = LlamaServerRuntime(executableURL: nil, pidFileURL: folder.appending(path: "pid"), logURL: folder.appending(path: "server.log"))
        #expect(quiet.environment(base: base)["VERDICT_REQUEST_LOG"] == nil)
    }
}
