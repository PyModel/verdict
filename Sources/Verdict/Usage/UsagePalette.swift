import AppKit
import SwiftUI
import VerdictDomain

enum UsagePalette {
    private static let slots: [(light: UInt32, dark: UInt32)] = [
        (0x00B894, 0x00A888),
        (0x6A4CE2, 0x9887EF),
        (0xF2A600, 0xD28E05),
        (0xEE7FAC, 0xE24D8B),
        (0x008A17, 0x0AAC23),
    ]

    static let other = Color.secondary

    private static let brands: [String: (light: UInt32, dark: UInt32)] = [
        "claude-code": (0xD97757, 0xD97757),
        "claude": (0xC15F3C, 0xCC6B47),
        "codex": (0x3B82F6, 0x3B82F6),
        "antigravity": (0x1E3A8A, 0x4F6FD8),
        "gemini": (0x8B5CF6, 0x8B5CF6),
        "cursor": (0x111111, 0xE5E5E5),
        "copilot": (0x2DA44E, 0x2EA043),
        "windsurf": (0x0FA394, 0x0FA394),
        "opencode": (0x6B7280, 0xA1A1AA),
        "cline": (0xD946EF, 0xD946EF),
        "roo-code": (0xD98A0A, 0xD98A0A),
        "kilo-code": (0xCA9A04, 0xEAB308),
        "kiro": (0x9046FF, 0xA06BFF),
        "qwen": (0x615CED, 0x7B77F0),
        "amp": (0xF34E3F, 0xF34E3F),
        "goose": (0x8B5E3C, 0xB07A52),
        "trae": (0xE11D48, 0xF43F5E),
        "junie": (0x16A34A, 0x22C55E),
        "pi": (0x64748B, 0x94A3B8),
        "kimi": (0x0EA5E9, 0x38BDF8),
        "grok": (0x111827, 0xE5E7EB),
        "codebuddy": (0x6366F1, 0x818CF8),
        "zencoder": (0xF97316, 0xFB923C),
        "devin": (0x10B981, 0x34D399),
        "openai": (0x10A37F, 0x10A37F),
    ]

    private static let brandColors: [String: Color] = brands.mapValues(dynamic)

    static let colors: [Color] = slots.map(dynamic)

    static func color(for agent: String, in order: [String]) -> Color {
        if let brand = brandIcon(for: agent).flatMap({ brandColors[$0] }) {
            return brand
        }
        let unbranded = order.filter { brandIcon(for: $0) == nil }
        guard let index = unbranded.firstIndex(of: agent), index < colors.count else { return other }
        return colors[index]
    }

    private static func brandIcon(for agent: String) -> String? {
        CodingAgent.all.first { $0.name == agent }?.icon
    }

    private static func dynamic(_ pair: (light: UInt32, dark: UInt32)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: dark ? pair.dark : pair.light)
        })
    }

}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
