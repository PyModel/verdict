import Foundation
import Testing
@testable import VerdictCore

struct ServerConfigTests {
    @Test func argumentsBindLoopbackAndCarryTheVisionProjector() {
        let config = ServerConfig(port: 9001, modelPath: "/m.gguf", mmprojPath: "/p.gguf")
        let arguments = config.serverArguments

        #expect(value(after: "--host", in: arguments) == "127.0.0.1")
        #expect(value(after: "--port", in: arguments) == "9001")
        #expect(value(after: "--model", in: arguments) == "/m.gguf")
        #expect(value(after: "--mmproj", in: arguments) == "/p.gguf")
        #expect(value(after: "--alias", in: arguments) == "pplx-decider-flash-v1.3")
        // Non-causal attention reads a question in one batch, so both sizes must match.
        #expect(value(after: "--batch-size", in: arguments) == value(after: "--ubatch-size", in: arguments))
    }

    @Test func textOnlyConfigLeavesOutTheProjector() {
        let config = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil)
        #expect(!config.serverArguments.contains("--mmproj"))
    }

    @Test func decisionsURLUsesThePort() {
        let config = ServerConfig(port: 8080, modelPath: "/m.gguf", mmprojPath: nil)
        #expect(config.decisionsURL.absoluteString == "http://127.0.0.1:8080/v1/decisions")
    }

    @Test func configFileRoundTripsAndAnUnreadableFileIsKept() throws {
        let folder = URL.temporaryDirectory.appending(path: "VerdictTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "config.json")

        let created = try ServerConfig.loadOrCreate(at: url)
        #expect(created == .defaultValue)

        var edited = created
        edited.port = 9100
        try edited.save(to: url)
        #expect(try ServerConfig.loadOrCreate(at: url) == edited)

        try Data("not json".utf8).write(to: url)
        #expect(throws: (any Error).self) { try ServerConfig.loadOrCreate(at: url) }
        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
    }

    private func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}
