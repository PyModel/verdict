import Foundation
import Testing
@testable import VerdictCore

struct ServerConfigTests {
    private static let keyFile = URL(filePath: "/tmp/verdict/api-key")

    @Test func argumentsBindLoopbackAndCarryTheVisionProjector() {
        let config = ServerConfig(port: 9001, modelPath: "/m.gguf", mmprojPath: "/p.gguf")
        let arguments = config.serverArguments(secretFile: Self.keyFile)

        #expect(value(after: "--host", in: arguments) == "127.0.0.1")
        #expect(value(after: "--port", in: arguments) == "9001")
        #expect(value(after: "--model", in: arguments) == "/m.gguf")
        #expect(value(after: "--mmproj", in: arguments) == "/p.gguf")
        #expect(value(after: "--alias", in: arguments) == "pplx-decider-flash-v1.3")
        #expect(!arguments.contains("--api-key-file"))
    }

    @Test func sharingWithAnAPIKeyBindsAllInterfacesAndRequiresTheKey() {
        let config = ServerConfig(port: 9001, modelPath: "/m.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey)
        let arguments = config.serverArguments(secretFile: Self.keyFile)

        #expect(value(after: "--host", in: arguments) == "0.0.0.0")
        #expect(value(after: "--api-key-file", in: arguments) == "/tmp/verdict/api-key")
        #expect(config.networkDecisionsURL(hostName: "mac-mini.local").absoluteString == "http://mac-mini.local:9001/v1/decisions")
    }

    @Test func networkAccessIsOpenToEveryClientByDefault() {
        let config = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, shareOnNetwork: true)
        #expect(config.networkAuth == .none)
        let arguments = config.serverArguments(secretFile: Self.keyFile)
        #expect(value(after: "--host", in: arguments) == "0.0.0.0")
        #expect(!arguments.contains("--api-key-file"))
    }

    @Test func loopbackNeverPassesASecretWhateverTheAuthMode() {
        for auth in NetworkAuth.allCases {
            let arguments = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, networkAuth: auth).serverArguments(secretFile: Self.keyFile)
            #expect(value(after: "--host", in: arguments) == "127.0.0.1")
            #expect(!arguments.contains("--api-key-file"))
        }
    }

    @Test func aConfigWrittenBeforeNetworkSharingLoadsAsLoopbackOnly() throws {
        let json = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080}"#
        let config = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        #expect(!config.shareOnNetwork)
        #expect(config.networkAuth == .none)
        #expect(config.mmprojPath == nil)
    }

    @Test func batchHoldsAWholePromptForNonCausalAttention() {
        let arguments = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil).serverArguments(secretFile: Self.keyFile)
        #expect(value(after: "--batch-size", in: arguments) == value(after: "--ubatch-size", in: arguments))
    }

    @Test func textOnlyConfigLeavesOutTheProjector() {
        let config = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil)
        #expect(!config.serverArguments(secretFile: Self.keyFile).contains("--mmproj"))
    }

    @Test func modelVariantIsTheQuantizationSuffix() {
        #expect(ServerConfig(modelPath: "/m/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil).modelVariant == "Q8_0")
        #expect(ServerConfig(modelPath: "/m/model.gguf", mmprojPath: nil).modelVariant == nil)
        #expect(ServerConfig(modelPath: "", mmprojPath: nil).modelVariant == nil)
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
