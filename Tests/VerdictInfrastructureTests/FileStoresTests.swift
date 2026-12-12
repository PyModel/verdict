import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct FileStoresTests {
    @Test func configStoreRoundTripsAndKeepsCorruptFilesUntouched() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "config.json")
        let defaults = ServerConfig.defaultConfig(modelsRoot: URL(filePath: "/models"), physicalMemory: 8 * ModelRelease.gibibyte)
        let store = FileServerConfigStore(fileURL: url, defaultConfig: defaults)

        let created = try store.load()
        #expect(created == StoredServerConfig(config: defaults))
        #expect(created.config.kvCacheType == .q8_0)

        var edited = created.config
        edited.port = try #require(ServerPort(rawValue: 9100))
        try store.save(edited)
        #expect(try store.load().config == edited)

        try Data("not json".utf8).write(to: url)
        #expect(throws: (any Error).self) { try store.load() }
        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
    }

    @Test func aConditionalConfigSavePreservesChangedOrUnreadableFiles() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "config.json")
        let initial = ServerConfig(modelPath: "/model.gguf", mmprojPath: nil)
        let store = FileServerConfigStore(fileURL: url, defaultConfig: initial)
        let original = try store.load().config
        var fallback = original
        fallback.recordOutOfMemory()
        fallback.runtimeSizes = RuntimeSizes(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384)
        #expect(try store.save(fallback, replacing: original))
        #expect(try store.load().config == fallback)
        let bytes = try Data(contentsOf: url)
        #expect(try !store.save(original, replacing: original))
        #expect(try Data(contentsOf: url) == bytes)

        try Data("not json".utf8).write(to: url)
        #expect(throws: (any Error).self) { try store.save(original, replacing: fallback) }
        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
    }

    @Test func secretStoreCreatesPrivateKeysAndValidatesPasswords() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Self.secretStore(in: folder)

        #expect(throws: NetworkSecretError.missing) { try store.readSecret(.apiKey) }
        #expect(try store.prepareLaunchSecret(.apiKey) == store.apiKeyURL)
        let key = try store.readSecret(.apiKey)
        let keyPerms = try FileManager.default.attributesOfItem(atPath: store.apiKeyURL.path(percentEncoded: false))[.posixPermissions] as? Int
        #expect(key.rawValue.hasPrefix("vk_") && key.rawValue.count == 67)
        #expect(keyPerms == 0o600)
        _ = try store.prepareLaunchSecret(.apiKey)
        #expect(try store.readSecret(.apiKey) == key)

        try Data("\n".utf8).write(to: store.apiKeyURL)
        #expect(throws: NetworkSecretError.missing) { try store.readSecret(.apiKey) }
        _ = try store.prepareLaunchSecret(.apiKey)
        #expect(try store.readSecret(.apiKey).rawValue.hasPrefix("vk_"))

        #expect(throws: NetworkSecretError.passwordNotSet) { try store.prepareLaunchSecret(.password) }
        #expect(!store.hasPassword())
        try Data(" \n".utf8).write(to: store.passwordURL)
        #expect(!store.hasPassword())
        try store.savePassword(NetworkPassword("correct-horse"))
        let pwPerms = try FileManager.default.attributesOfItem(atPath: store.passwordURL.path(percentEncoded: false))[.posixPermissions] as? Int
        #expect(store.hasPassword())
        #expect(try store.readSecret(.password).rawValue == "correct-horse")
        #expect(try store.prepareLaunchSecret(.password) == store.passwordURL)
        #expect(pwPerms == 0o600)
    }

    @Test func anUnreadableAPIKeyIsReportedInsteadOfReplaced() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Self.secretStore(in: folder)
        _ = try store.prepareLaunchSecret(.apiKey)
        let original = try Data(contentsOf: store.apiKeyURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.apiKeyURL.path(percentEncoded: false))
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: store.apiKeyURL.path(percentEncoded: false)) }

        #expect(throws: NetworkSecretError.self) { try store.prepareLaunchSecret(.apiKey) }

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: store.apiKeyURL.path(percentEncoded: false))
        #expect(try Data(contentsOf: store.apiKeyURL) == original)
    }

    private static func secretStore(in folder: URL) -> FileNetworkSecretStore {
        FileNetworkSecretStore(apiKeyURL: folder.appending(path: "api-key"), passwordURL: folder.appending(path: "network-password"))
    }


    @Test func logReaderTailsWholeLinesKeepsStableIDsAndSkipsUnchanged() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "server.log")
        try Data(((1...20).map { "line \($0)" }.joined(separator: "\n") + "\n").utf8).write(to: file)
        let reader = FileLogReader(fileURL: file, byteLimit: 60)

        let first = try #require(try reader.readLinesIfChanged(since: nil))
        #expect(first.lines.last?.message == "line 20")
        #expect(try reader.readLinesIfChanged(since: first.stamp) == nil)

        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("line 21\nline 22\n".utf8))
        try handle.close()

        let second = try #require(try reader.readLinesIfChanged(since: first.stamp))
        let shared = Set(first.lines.map(\.message)).intersection(second.lines.map(\.message))
        #expect(!shared.isEmpty)
        for message in shared {
            #expect(first.lines.first { $0.message == message }?.id == second.lines.first { $0.message == message }?.id)
        }
    }

    @Test func diagnosticReportsStoreFindsOnlyNewVerdictAndServerCrashes() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = Date(timeIntervalSinceNow: -3600)
        let ours = #"{"procName":"llama-server","parentProc":"Verdict","threads":[]}"#
        let foreign = #"{"procName":"llama-server","parentProc":"zsh","procPath":"/Users/x/llama.cpp/build/bin/llama-server","threads":[]}"#
        let ips = URLSessionCrashTelemetryTests.ips
        let files = [
            "Verdict-old.ips": ips,
            "Verdict-new.ips": ips,
            "Verdict-other.ips": ips.replacingOccurrences(of: "com.pymodel.verdict", with: "com.example.verdict"),
            "llama-server-ours.ips": #"{"name":"llama-server"}"# + "\n" + ours,
            "llama-server-foreign.ips": #"{"name":"llama-server"}"# + "\n" + foreign,
            "Safari-new.ips": ips,
            "Verdict-new.txt": ips,
        ]
        for (name, text) in files {
            let url = folder.appending(path: name)
            try Data(text.utf8).write(to: url)
            if name.contains("old") {
                try FileManager.default.setAttributes([.modificationDate: old.addingTimeInterval(-60)], ofItemAtPath: url.path(percentEncoded: false))
            }
        }

        let store = DiagnosticReportsStore(folder: folder)
        #expect(Set(try store.findReports(after: old).map(\.fileName)) == ["Verdict-new.ips", "llama-server-ours.ips"])
        #expect(try store.findReports(after: nil).count == 3)
        #expect(try DiagnosticReportsStore(folder: folder.appending(path: "missing")).findReports(after: nil).isEmpty)
        let notAFolder = folder.appending(path: "file.txt")
        try Data("x".utf8).write(to: notAFolder)
        #expect(throws: (any Error).self) { try DiagnosticReportsStore(folder: notAFolder).findReports(after: nil) }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VERDICT_INTERACTIVE_KEYCHAIN_TESTS"] == "1"))
    func keychainTokenStoreRoundTrips() throws {
        let store = KeychainTokenStore(service: "com.pymodel.verdict.tests.\(UUID().uuidString)")
        defer { try? store.delete() }

        #expect(try !store.exists())
        #expect(try store.load() == nil)
        let first = try #require(HuggingFaceToken("hf_first123456"))
        let second = try #require(HuggingFaceToken("hf_second123456"))
        try store.save(first)
        #expect(try store.exists())
        #expect(try store.load() == first)
        try store.save(second)
        #expect(try store.load() == second)
        try store.delete()
        #expect(try !store.exists())
    }

    @Test func aMissingLogIsReportedAsNotWrittenYet() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FileLogReader(fileURL: folder.appending(path: "server.log"))
        #expect(throws: LogReadError.notWrittenYet) { try reader.readLinesIfChanged(since: nil) }
    }

    @Test(arguments: [true, false])
    func aWindowStartingOnALineBoundaryKeepsThatLine(cutOnBoundary: Bool) throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "server.log")
        let text = "first line\nsecond\nthird\n"
        try Data(text.utf8).write(to: file)
        let limit = cutOnBoundary ? "second\nthird\n".utf8.count : "econd\nthird\n".utf8.count
        let lines = try FileLogReader.lines(of: file, limit: limit)
        #expect(lines.map(\.message) == (cutOnBoundary ? ["second", "third"] : ["third"]))
        #expect(lines.last?.id == "first line\nsecond\n".utf8.count)
    }
}
