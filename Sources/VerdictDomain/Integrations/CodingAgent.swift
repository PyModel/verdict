import Foundation

public struct CodingAgent: Identifiable, Equatable, Sendable {
    public enum Setup: Equatable, Sendable {
        case claudeCLI
        case codexCLI
        case geminiCLI
        case mcpServersJSON
        case vsCodeJSON
        case openCodeJSON

        public var title: String {
            switch self {
            case .claudeCLI, .codexCLI, .geminiCLI: "Terminal command"
            case .mcpServersJSON: "mcpServers JSON"
            case .vsCodeJSON: "VS Code mcp.json"
            case .openCodeJSON: "opencode.json"
            }
        }
    }

    public let icon: String
    public let name: String
    public let setup: Setup

    public var id: String { icon }

    public init(icon: String, name: String, setup: Setup) {
        self.icon = icon
        self.name = name
        self.setup = setup
    }

    public static let installCommand = "npm install -g @pymodel/verdict-mcp"

    public static let featuredIDs = ["claude-code", "codex", "cursor", "gemini"]

    public static let all: [CodingAgent] = [
        CodingAgent(icon: "claude-code", name: "Claude Code", setup: .claudeCLI),
        CodingAgent(icon: "codex", name: "Codex", setup: .codexCLI),
        CodingAgent(icon: "gemini", name: "Gemini CLI", setup: .geminiCLI),
        CodingAgent(icon: "cursor", name: "Cursor", setup: .mcpServersJSON),
        CodingAgent(icon: "copilot", name: "GitHub Copilot", setup: .vsCodeJSON),
        CodingAgent(icon: "windsurf", name: "Windsurf", setup: .mcpServersJSON),
        CodingAgent(icon: "opencode", name: "OpenCode", setup: .openCodeJSON),
        CodingAgent(icon: "claude", name: "Claude Desktop", setup: .mcpServersJSON),
        CodingAgent(icon: "cline", name: "Cline", setup: .mcpServersJSON),
        CodingAgent(icon: "roo-code", name: "Roo Code", setup: .mcpServersJSON),
        CodingAgent(icon: "kilo-code", name: "Kilo Code", setup: .mcpServersJSON),
        CodingAgent(icon: "kiro", name: "Kiro", setup: .mcpServersJSON),
        CodingAgent(icon: "antigravity", name: "Antigravity", setup: .mcpServersJSON),
        CodingAgent(icon: "qwen", name: "Qwen Code", setup: .mcpServersJSON),
        CodingAgent(icon: "amp", name: "Amp", setup: .mcpServersJSON),
        CodingAgent(icon: "goose", name: "Goose", setup: .mcpServersJSON),
        CodingAgent(icon: "trae", name: "Trae", setup: .mcpServersJSON),
        CodingAgent(icon: "junie", name: "Junie", setup: .mcpServersJSON),
        CodingAgent(icon: "pi", name: "Pi", setup: .mcpServersJSON),
        CodingAgent(icon: "kimi", name: "Kimi", setup: .mcpServersJSON),
        CodingAgent(icon: "grok", name: "Grok", setup: .mcpServersJSON),
        CodingAgent(icon: "codebuddy", name: "CodeBuddy", setup: .mcpServersJSON),
        CodingAgent(icon: "zencoder", name: "Zencoder", setup: .mcpServersJSON),
        CodingAgent(icon: "devin", name: "Devin", setup: .mcpServersJSON),
        CodingAgent(icon: "openai", name: "ChatGPT", setup: .mcpServersJSON),
    ]

    public static var featured: [CodingAgent] {
        featuredIDs.compactMap { id in all.first { $0.id == id } }
    }

    public static func find(id: CodingAgent.ID) -> CodingAgent {
        all.first { $0.id == id } ?? all[0]
    }

    public func snippet(baseURL: URL, needsKey: Bool) -> String {
        var env = [("JEV_API_BASE_URL", baseURL.absoluteString)]
        if needsKey {
            env.append(("JEV_API_KEY", "<your key>"))
        }
        switch setup {
        case .claudeCLI:
            return (["claude mcp add verdict"] + env.map { "-e " + Self.shellQuoted("\($0.0)=\($0.1)") } + ["-- verdict-mcp"]).joined(separator: Self.lineBreak)
        case .codexCLI:
            return (["codex mcp add verdict"] + env.map { "--env " + Self.shellQuoted("\($0.0)=\($0.1)") } + ["-- verdict-mcp"]).joined(separator: Self.lineBreak)
        case .geminiCLI:
            return (["gemini mcp add"] + env.map { "-e " + Self.shellQuoted("\($0.0)=\($0.1)") } + ["verdict verdict-mcp"]).joined(separator: Self.lineBreak)
        case .mcpServersJSON:
            return Self.json(["mcpServers": ["verdict": ["command": "verdict-mcp", "env": Dictionary(uniqueKeysWithValues: env)]]])
        case .vsCodeJSON:
            return Self.json(["servers": ["verdict": ["type": "stdio", "command": "verdict-mcp", "env": Dictionary(uniqueKeysWithValues: env)]]])
        case .openCodeJSON:
            return Self.json(["mcp": ["verdict": ["type": "local", "command": ["verdict-mcp"], "environment": Dictionary(uniqueKeysWithValues: env)]]])
        }
    }

    private static let lineBreak = " \\\n  "

    public static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    private static func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }
}
