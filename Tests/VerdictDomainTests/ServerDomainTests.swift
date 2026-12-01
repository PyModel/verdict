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
}
