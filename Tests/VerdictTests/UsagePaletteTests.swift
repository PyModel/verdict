import SwiftUI
import Testing
import VerdictDomain
@testable import Verdict

@MainActor
struct UsagePaletteTests {
    @Test func everyCodingAgentHasItsOwnBrandColor() {
        let order = CodingAgent.all.map(\.name)
        let colors = order.map { UsagePalette.color(for: $0, in: order) }
        #expect(!colors.contains(UsagePalette.other))
        #expect(Set(colors.map { "\($0)" }).count == colors.count)
    }

    @Test func unknownClientsTakePaletteSlotsAfterBrands() {
        let order = ["Claude Code", "my-tool", "Codex", "curl"]
        #expect(UsagePalette.color(for: "my-tool", in: order) == UsagePalette.colors[0])
        #expect(UsagePalette.color(for: "curl", in: order) == UsagePalette.colors[1])
        #expect(UsagePalette.color(for: "Claude Code", in: order) == UsagePalette.color(for: "Claude Code", in: []))
    }
}
