import Foundation

extension CodingAgent {
    private static let clientKeys: [(key: String, icon: String)] = [
        ("claudecode", "claude-code"),
        ("claude", "claude"),
        ("codex", "codex"),
        ("gemini", "gemini"),
        ("cursor", "cursor"),
        ("copilot", "copilot"),
        ("vscode", "copilot"),
        ("visualstudiocode", "copilot"),
        ("windsurf", "windsurf"),
        ("opencode", "opencode"),
        ("cline", "cline"),
        ("roo", "roo-code"),
        ("kilo", "kilo-code"),
        ("kiro", "kiro"),
        ("antigravity", "antigravity"),
        ("agy", "antigravity"),
        ("qwen", "qwen"),
        ("amp", "amp"),
        ("goose", "goose"),
        ("trae", "trae"),
        ("junie", "junie"),
        ("pi", "pi"),
        ("kimi", "kimi"),
        ("grok", "grok"),
        ("codebuddy", "codebuddy"),
        ("zencoder", "zencoder"),
        ("devin", "devin"),
        ("chatgpt", "openai"),
        ("openai", "openai"),
    ]

    public static func matching(client: String) -> CodingAgent? {
        let words = client.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !words.isEmpty else { return nil }
        let joined = words.joined()
        let match = clientKeys.first { entry in
            entry.key.count <= 3 ? words.contains(entry.key) : joined.contains(entry.key)
        }
        return match.flatMap { entry in all.first { $0.icon == entry.icon } }
    }
}
