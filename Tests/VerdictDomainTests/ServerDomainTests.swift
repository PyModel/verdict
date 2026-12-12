import Foundation
import Testing
@testable import VerdictDomain

struct ServerDomainTests {
    @Test func aConfigWrittenBeforeNetworkSharingLoadsAsLoopbackOnly() throws {
        let json = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080}"#
        let config = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        #expect(config.networkBinding == .loopbackOnly)
        #expect(config.port == ServerPort(rawValue: 8080))
        #expect(config.mmprojPath == nil)

        #expect(config.kvCacheType == .f16)
        #expect(try ServerConfig.decodeStored(from: Data(json.utf8)).repairs.isEmpty)
    }

    @Test(arguments: [80, 0, 70_000])
    func aStoredPortOutsideTheAllowedRangeLoadsWithTheDefaultAndSaysSo(port: Int) throws {
        let json = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":\#(port)}"#
        let stored = try ServerConfig.decodeStored(from: Data(json.utf8))
        #expect(stored.config.port == .default)
        #expect(stored.repairs.count == 1)
        #expect(stored.repairs.first?.contains("port \(port)") == true)
    }

    @Test(arguments: [
        (131_072, 2, 65_536, 65_536),
        (65_536, 2, 16_384, 16_384),
        (65_536, 1, 32_768, 32_768),
        (16_384, 4, 32_768, 4_096),
    ])
    func eachRequestGetsTheSmallerOfItsSlotAndTheBatch(context: Int, slots: Int, batch: Int, limit: Int) {
        let config = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, contextSize: context, parallelSlots: slots, batchSize: batch)
        #expect(config.runtimeSizes.tokensPerRequest == limit)
    }

    static func config27B(_ sizes: RuntimeSizes, tuning: RuntimeTuning = .automatic, kv: KVCacheType = .q4_0) -> ServerConfig {
        var config = ServerConfig(modelPath: "", mmprojPath: nil, kvCacheType: kv, runtimeTuning: tuning)
        ModelRelease.decider27BQ4.apply(to: &config, root: URL(filePath: "/models"))
        config.runtimeSizes = sizes
        return config
    }

    @Test func sizesVerdictChoseFollowTheModelAndThisMac() {
        let legacy = Self.config27B(RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768))
        let followed = legacy.followingRecommendation(of: .decider27BQ4, physicalMemory: 128 * ModelRelease.gibibyte)
        #expect(followed.runtimeSizes == RuntimeSizes(contextSize: 131_072, parallelSlots: 2, batchSize: 65_536))
        #expect(followed.kvCacheType == .q4_0)
        #expect(followed.runtimeTuning == .automatic)

        let smallMac = legacy.followingRecommendation(of: .decider27BQ4, physicalMemory: 32 * ModelRelease.gibibyte)
        #expect(smallMac.runtimeSizes == RuntimeSizes(contextSize: 16_384, parallelSlots: 1, batchSize: 16_384))
    }

    @Test(arguments: [
        (RuntimeSizes(contextSize: 50_000, parallelSlots: 2, batchSize: 25_000), RuntimeTuning.automatic),
        (RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768), RuntimeTuning.manual),
    ])
    func handSetOrPinnedSizesAreKept(sizes: RuntimeSizes, tuning: RuntimeTuning) {
        let config = Self.config27B(sizes, tuning: tuning)
        #expect(config.followingRecommendation(of: .decider27BQ4, physicalMemory: 128 * ModelRelease.gibibyte) == config)
    }

    @Test func followingTheRecommendationStaysBelowSizesThatRanOutOfMemory() {
        var config = ServerConfig(modelPath: "", mmprojPath: nil)
        config.runtimeSizes = RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768)
        config.recordOutOfMemory()
        let followed = config.followingRecommendation(of: .deciderFlash, physicalMemory: 32 * ModelRelease.gibibyte)
        #expect(followed.runtimeSizes == RuntimeSizes(contextSize: 32_768, parallelSlots: 2, batchSize: 16_384))
        #expect(followed.failedRuntimeSizes == config.failedRuntimeSizes)
    }

    @Test func sizesThatRanOutOfMemoryAreReadWrittenAndOptional() throws {
        let base = #"{"batchSize":16384,"contextSize":32768,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080"#
        #expect(try ServerConfig.decodeStored(from: Data((base + "}").utf8)).config.failedRuntimeSizes == nil)
        let unreadable = try ServerConfig.decodeStored(from: Data((base + #","outOfMemoryRuntime":"big"}"#).utf8))
        #expect(unreadable.config.failedRuntimeSizes == nil)
        let unbound = #","outOfMemoryRuntime":{"contextSize":65536,"parallelSlots":2,"batchSize":32768}}"#
        #expect(try ServerConfig.decodeStored(from: Data((base + unbound).utf8)).config.failedRuntimeSizes == nil)

        var config = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil)
        config.recordOutOfMemory()
        let written = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(ServerConfig.self, from: written) == config)
    }

    @Test func summaryNamesSizesThatRanOutOfMemoryOnlyWhenThereAreSome() {
        var config = ServerConfig(modelPath: "/m/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil)
        #expect(!config.diagnosticSummary(state: .stopped, appVersion: "1", systemVersion: "27").contains("GPU memory"))
        config.recordOutOfMemory()
        #expect(config.diagnosticSummary(state: .stopped, appVersion: "1", systemVersion: "27")
            .contains("Ran out of GPU memory at: context 65536, parallel 2, batch 32768"))
    }

    @Test func aModelOutsideTheCatalogKeepsItsSizes() {
        let config = Self.config27B(RuntimeSizes(contextSize: 65_536, parallelSlots: 2, batchSize: 32_768))
        #expect(config.followingRecommendation(of: nil, physicalMemory: 128 * ModelRelease.gibibyte) == config)
    }

    @Test func runtimeTuningIsReadWrittenAndRepaired() throws {
        let base = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080"#
        #expect(try ServerConfig.decodeStored(from: Data((base + "}").utf8)).config.runtimeTuning == .automatic)
        #expect(try ServerConfig.decodeStored(from: Data((base + #","runtimeTuning":"manual"}"#).utf8)).config.runtimeTuning == .manual)

        let unknown = try ServerConfig.decodeStored(from: Data((base + #","runtimeTuning":"sometimes"}"#).utf8))
        #expect(unknown.config.runtimeTuning == .automatic)
        #expect(unknown.repairs == ["config.json sets runtimeTuning to \"sometimes\", which Verdict does not know. Verdict uses automatic."])

        let pinned = ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, runtimeTuning: .manual)
        let written = try JSONEncoder().encode(pinned)
        #expect(String(decoding: written, as: UTF8.self).contains(#""runtimeTuning":"manual""#))
        #expect(try JSONDecoder().decode(ServerConfig.self, from: written) == pinned)
    }

    @Test func urlsUsePortAndHost() throws {
        let config = ServerConfig(port: try #require(ServerPort(rawValue: 8080)), modelPath: "/m.gguf", mmprojPath: nil)
        #expect(config.baseURL.absoluteString == "http://127.0.0.1:8080")
        #expect(config.decisionsURL.absoluteString == "http://127.0.0.1:8080/v1/decisions")
        #expect(config.networkDecisionsURL(hostName: "mac-mini.local")?.absoluteString == "http://mac-mini.local:8080/v1/decisions")
        #expect(config.networkBaseURL(hostName: "fe80::1%en0") == nil)
    }

    @Test func summaryNamesTheSetupWithoutSecretsOrPaths() throws {
        let config = ServerConfig(port: try #require(ServerPort(rawValue: 8080)), modelPath: "/Users/someone/models/gguf/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil, shareOnNetwork: true, networkAuth: .apiKey)
        let summary = config.diagnosticSummary(state: .ready(images: false), appVersion: "0.1.0 (7)", systemVersion: "27.2")

        #expect(summary.contains("Verdict 0.1.0 (7)"))
        #expect(summary.contains("Address: http://127.0.0.1:8080/v1/decisions"))
        #expect(summary.contains("Network access: on, sign-in API Key"))
        #expect(summary.contains("Model: pplx-decider-flash-v1.3 (Q8_0)"))
        #expect(!summary.contains("/Users/someone"))
        #expect(!summary.contains("gguf/"))
    }

    @Test func acceptsUnprivilegedPortsOnly() throws {
        #expect(PortInput("8080") == .valid(try #require(ServerPort(rawValue: 8080))))
        #expect(PortInput(" 9001 ") == .valid(try #require(ServerPort(rawValue: 9001))))
        #expect(PortInput("1024") == .valid(try #require(ServerPort(rawValue: 1024))))
        #expect(PortInput("65535") == .valid(try #require(ServerPort(rawValue: 65535))))
        for text in ["", "80", "65536", "80a", "-8080", "８０８０", "99999999999999999999"] {
            if case .valid = PortInput(text) { Issue.record("\(text) should be rejected") }
        }
    }

    @Test func passwordPolicyRejectsShortSpacesAndCommentsAndRedacts() throws {
        for weak in ["short", "has space1", "#comment1", ""] {
            #expect(throws: NetworkSecretError.weakPassword) { try NetworkPassword(weak) }
        }
        let valid = try NetworkPassword("correct-horse")
        #expect(valid.rawValue == "correct-horse")
        #expect(String(describing: valid) == "<redacted>")
    }

    @Test func secretsNeverAppearInDescriptionsDumpsOrMirrors() throws {
        let secrets: [any RedactedSecret] = [
            try NetworkPassword("correct-horse"),
            try #require(HuggingFaceToken("hf_SecretValue123")),
            try #require(NetworkSecret("vk_secretvalue")),
        ]
        for secret in secrets {
            var dumped = ""
            dump(secret, to: &dumped)
            let endpoint = DecisionEndpoint(url: URL(filePath: "/"), bearerToken: NetworkSecret(secret.rawValue))
            for rendered in [String(describing: secret), String(reflecting: secret), dumped, "\(endpoint)", String(reflecting: endpoint)] {
                #expect(!rendered.contains(secret.rawValue), "\(rendered)")
            }
            #expect(Mirror(reflecting: secret).children.isEmpty)
        }
    }

    @Test func storedCountsBelowOneAndUnknownChoicesLoadWithDefaultsAndSaySo() throws {
        let json = #"{"batchSize":-5,"contextSize":0,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":0,"port":8080,"kvCacheType":"q2","networkAuth":"oauth"}"#
        let stored = try ServerConfig.decodeStored(from: Data(json.utf8))
        let fallback = ServerConfig(modelPath: "", mmprojPath: nil)

        #expect(stored.config.contextSize == fallback.contextSize)
        #expect(stored.config.parallelSlots == fallback.parallelSlots)
        #expect(stored.config.batchSize == fallback.batchSize)
        #expect(stored.config.kvCacheType == .f16)
        #expect(stored.config.networkAuth == .none)
        #expect(stored.repairs.count == 5)
        for key in ["contextSize", "parallelSlots", "batchSize", "kvCacheType", "networkAuth"] {
            #expect(stored.repairs.contains { $0.contains(key) }, "\(key)")
        }
    }

    @Test func aPortTooLongForAnIntegerIsOutOfRangeNotNonNumeric() {
        #expect(ServerPort.parse("99999999999999999999") == .failure(.outOfRange))
        #expect(ServerPort.parse("80a") == .failure(.notANumber))
    }

    @Test func passwordsAreLimitedToPrintableASCII() throws {
        for weak in ["tab\there1", "pässwörd12", "emoji👍pass", "line\nbreak1", "nb\u{00A0}space12"] {
            #expect(throws: NetworkSecretError.weakPassword) { try NetworkPassword(weak) }
        }
        #expect(try NetworkPassword("A~!@#$%^&*()_+").rawValue == "A~!@#$%^&*()_+")
    }

    @Test func choiceValuesThatAreNotTextLoadWithDefaultsAndSaySo() throws {
        let json = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080,"kvCacheType":8,"networkAuth":true}"#
        let stored = try ServerConfig.decodeStored(from: Data(json.utf8))

        #expect(stored.config.kvCacheType == .f16)
        #expect(stored.config.networkAuth == .none)
        #expect(stored.repairs.count == 2)
        #expect(stored.repairs.allSatisfy { $0.contains("a value that is not text") })
        let nulls = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080,"kvCacheType":null,"networkAuth":null}"#
        #expect(try ServerConfig.decodeStored(from: Data(nulls.utf8)).repairs.isEmpty)
    }

    @Test func theWeakPasswordMessageNamesTheCharacterRule() {
        #expect(NetworkSecretError.weakPassword.localizedDescription.contains("ASCII"))
    }

    @Test func anInvalidIdleTimerIsRepairedAndSaysSo() throws {
        let base = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080"#
        for (extra, shown) in [(#","idleSleepMinutes":-4"#, "-4"), (#","idleSleepMinutes":"soon""#, "a value that is not a whole number")] {
            let stored = try ServerConfig.decodeStored(from: Data((base + extra + "}").utf8))
            #expect(stored.config.idleSleepMinutes == 15)
            #expect(stored.repairs.contains { $0.contains("idleSleepMinutes to \(shown)") && $0.contains("Verdict uses 15") })
        }
        for extra in ["", #","idleSleepMinutes":0"#, #","idleSleepMinutes":30"#] {
            #expect(try ServerConfig.decodeStored(from: Data((base + extra + "}").utf8)).repairs.isEmpty)
        }
    }

    @Test func idleSleepDefaultsToFifteenMinutesAndReadsOffAndBadValues() throws {
        let base = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080"#
        func decode(_ extra: String) throws -> ServerConfig {
            try JSONDecoder().decode(ServerConfig.self, from: Data((base + extra + "}").utf8))
        }
        #expect(try decode("").idleSleepMinutes == 15)
        #expect(try decode(#","idleSleepMinutes":0"#).idleSleepSeconds == nil)
        #expect(try decode(#","idleSleepMinutes":30"#).idleSleepSeconds == 1800)
        #expect(try decode(#","idleSleepMinutes":-4"#).idleSleepMinutes == 15)
        #expect(try decode(#","idleSleepMinutes":"soon""#).idleSleepMinutes == 15)
        let saved = try JSONEncoder().encode(ServerConfig(modelPath: "/m.gguf", mmprojPath: nil, idleSleepMinutes: 5))
        #expect(try JSONDecoder().decode(ServerConfig.self, from: saved).idleSleepMinutes == 5)
    }
}
