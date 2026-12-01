import Foundation
import Testing
@testable import VerdictDomain

struct ServerDomainTests {
    @Test func aConfigWrittenBeforeNetworkSharingLoadsAsLoopbackOnly() throws {
        let json = #"{"batchSize":32768,"contextSize":65536,"modelAlias":"a","modelPath":"/m.gguf","parallelSlots":2,"port":8080}"#
        let config = try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8))
        #expect(!config.shareOnNetwork)
        #expect(config.networkAuth == .none)
        #expect(config.mmprojPath == nil)
    }

    @Test func modelVariantIsTheQuantizationSuffix() {
        #expect(ServerConfig(modelPath: "/m/pplx-decider-flash-v1.3-Q8_0.gguf", mmprojPath: nil).modelVariant == "Q8_0")
        #expect(ServerConfig(modelPath: "/m/model.gguf", mmprojPath: nil).modelVariant == nil)
        #expect(ServerConfig(modelPath: "", mmprojPath: nil).modelVariant == nil)
    }

    @Test func urlsUsePortAndHost() {
        let config = ServerConfig(port: 8080, modelPath: "/m.gguf", mmprojPath: nil)
        #expect(config.baseURL.absoluteString == "http://127.0.0.1:8080")
        #expect(config.decisionsURL.absoluteString == "http://127.0.0.1:8080/v1/decisions")
        #expect(config.networkDecisionsURL(hostName: "mac-mini.local").absoluteString == "http://mac-mini.local:8080/v1/decisions")
    }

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

    @Test func acceptsUnprivilegedPortsOnly() {
        #expect(PortInput("8080") == .valid(8080))
        #expect(PortInput(" 9001 ") == .valid(9001))
        #expect(PortInput("1024") == .valid(1024))
        #expect(PortInput("65535") == .valid(65535))
        for text in ["", "80", "65536", "80a", "-8080", "８０８０", "99999999999999999999"] {
            if case .valid = PortInput(text) { Issue.record("\(text) should be rejected") }
        }
    }

    @Test func passwordPolicyRejectsShortSpacesAndComments() {
        for weak in ["short", "has space1", "#comment1", ""] {
            #expect(!NetworkSecretPolicy.isAcceptablePassword(weak))
        }
        #expect(NetworkSecretPolicy.isAcceptablePassword("correct-horse"))
    }
}
