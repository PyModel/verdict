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

    @Test func quantizedKVCacheEnablesFlashAttentionAndCacheTypes() {
        let f16Args = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, kvCacheType: .f16).serverArguments(secretFile: Self.keyFile)
        #expect(!f16Args.contains("--cache-type-k"))

        let q8Args = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, kvCacheType: .q8_0).serverArguments(secretFile: Self.keyFile)
        #expect(value(after: "--flash-attn", in: q8Args) == "on")
        #expect(value(after: "--cache-type-k", in: q8Args) == "q8_0")
        #expect(value(after: "--cache-type-v", in: q8Args) == "q8_0")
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

struct PortInputTests {
    @Test func acceptsUnprivilegedPortsOnly() {
        #expect(PortInput("8080") == .valid(8080))
        #expect(PortInput(" 9001 ") == .valid(9001))
        #expect(PortInput("1024") == .valid(1024))
        #expect(PortInput("65535") == .valid(65535))
        for text in ["", "80", "65536", "80a", "-8080", "８０８０", "99999999999999999999"] {
            #expect(PortInput(text) != .valid(Int(text) ?? -1), "\(text)")
            if case .valid = PortInput(text) { Issue.record("\(text) should be rejected") }
        }
    }
}

struct DiagnosticSummaryTests {
    @Test func summaryNamesTheSetupWithoutSecretsOrPaths() {
        let config = ServerConfig(port: 8080, modelPath: "/Users/someone/models/gguf/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey)
        let summary = config.diagnosticSummary(state: .ready(images: false), appVersion: "0.1.0 (7)", systemVersion: "27.2")

        #expect(summary.contains("Verdict 0.1.0 (7)"))
        #expect(summary.contains("Address: http://127.0.0.1:8080/v1/decisions"))
        #expect(summary.contains("Network access: on, sign-in API Key"))
        #expect(summary.contains("Model: pplx-decider-flash-v1.3 (Q8_0)"))
        #expect(!summary.contains("/Users/someone"))
        #expect(!summary.contains("gguf/"))
        #expect(!summary.contains("vk_"))
    }

    @Test func baseURLIsTheServerRoot() {
        #expect(ServerConfig(port: 8080, modelPath: "/m.gguf", mmprojPath: nil).baseURL.absoluteString == "http://127.0.0.1:8080")
    }
}

struct DraftPasteTests {
    @Test func pasteAddsToTheTextOnItsOwnLine() {
        #expect(VerificationDraft.appending("new", to: "") == "new")
        #expect(VerificationDraft.appending("new", to: "old") == "old\nnew")
        #expect(VerificationDraft.appending("new", to: "old\n") == "old\nnew")
    }
}

struct TextStatsTests {
    @Test func countsLinesAndCharacters() {
        #expect(TextStats(counting: "") == .empty)
        #expect(TextStats(counting: "one") == TextStats(lines: 1, characters: 3))
        #expect(TextStats(counting: "a\nb\n") == TextStats(lines: 3, characters: 4))
        #expect(TextStats(counting: "é👍🏽") == TextStats(lines: 1, characters: 2))
    }
}
