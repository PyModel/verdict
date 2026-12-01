import Foundation
import Testing
@testable import VerdictDomain

struct CodingAgentTests {
    static let base = ServerConfig(port: ServerPort(rawValue: 8080)!, modelPath: "/m.gguf", mmprojPath: nil).systemOneURL

    static func agent(_ icon: String) -> CodingAgent {
        CodingAgent.all.first { $0.icon == icon }!
    }

    @Test func everyAgentHasItsIconFileAndAUniqueName() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/AgentIcons").standardized
        for agent in CodingAgent.all {
            #expect(FileManager.default.fileExists(atPath: folder.appending(path: "\(agent.icon).svg").path(percentEncoded: false)), "\(agent.icon)")
        }
        #expect(Set(CodingAgent.all.map(\.name)).count == CodingAgent.all.count)
        #expect(CodingAgent.featured.map(\.id) == CodingAgent.featuredIDs)
        #expect(CodingAgent.find(id: "unknown").id == CodingAgent.all[0].id)
    }

    @Test func cliAgentsGetTheirOwnAddCommand() {
        #expect(Self.agent("claude-code").snippet(baseURL: Self.base, needsKey: false)
            == "claude mcp add verdict \\\n  -e 'JEV_API_BASE_URL=http://127.0.0.1:8080/v1/systemone' \\\n  -- verdict-mcp")
        #expect(Self.agent("codex").snippet(baseURL: Self.base, needsKey: true)
            == "codex mcp add verdict \\\n  --env 'JEV_API_BASE_URL=http://127.0.0.1:8080/v1/systemone' \\\n  --env 'JEV_API_KEY=<your key>' \\\n  -- verdict-mcp")
        #expect(Self.agent("gemini").snippet(baseURL: Self.base, needsKey: false)
            == "gemini mcp add \\\n  -e 'JEV_API_BASE_URL=http://127.0.0.1:8080/v1/systemone' \\\n  verdict verdict-mcp")
    }

    @Test func shellValuesAreSingleQuoted() {
        #expect(CodingAgent.shellQuoted("a b") == "'a b'")
        #expect(CodingAgent.shellQuoted("it's") == #"'it'\''s'"#)
        #expect(CodingAgent.shellQuoted("$(rm -rf ~)") == "'$(rm -rf ~)'")
    }

    @Test func jsonAgentsGetTheirConfigShape() throws {
        let cursor = try JSONSerialization.jsonObject(with: Data(Self.agent("cursor").snippet(baseURL: Self.base, needsKey: false).utf8)) as! [String: Any]
        let entry = (cursor["mcpServers"] as! [String: Any])["verdict"] as! [String: Any]
        #expect(entry["command"] as? String == "verdict-mcp")
        #expect(entry["env"] as? [String: String] == ["JEV_API_BASE_URL": "http://127.0.0.1:8080/v1/systemone"])

        let copilot = try JSONSerialization.jsonObject(with: Data(Self.agent("copilot").snippet(baseURL: Self.base, needsKey: false).utf8)) as! [String: Any]
        #expect(((copilot["servers"] as! [String: Any])["verdict"] as! [String: Any])["type"] as? String == "stdio")

        let opencode = try JSONSerialization.jsonObject(with: Data(Self.agent("opencode").snippet(baseURL: Self.base, needsKey: true).utf8)) as! [String: Any]
        let local = (opencode["mcp"] as! [String: Any])["verdict"] as! [String: Any]
        #expect(local["command"] as? [String] == ["verdict-mcp"])
        #expect((local["environment"] as? [String: String])?["JEV_API_KEY"] == "<your key>")
    }
}
