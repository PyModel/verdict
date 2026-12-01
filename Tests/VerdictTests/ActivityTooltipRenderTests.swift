import AppKit
import SwiftUI
import Testing
import VerdictDomain
@testable import Verdict

@MainActor
struct ActivityTooltipRenderTests {
    static let now = Date(timeIntervalSince1970: 1_796_169_600)
    static let clients = ["claude-code", "codex", "curl", "node", "antigravity-cli", "pi", "opencode"]

    static var snapshot: UsageSnapshot {
        let day: Double = 86_400
        var lines: [Substring] = []
        func add(_ time: Date, _ client: String, _ count: Int) {
            for index in 0..<count {
                let ms = Int((time.timeIntervalSince1970 + Double(index)) * 1000)
                lines.append(Substring(#"{"time_ms":\#(ms),"client":"\#(client)","status":200,"duration_ms":40,"input_tokens":300,"questions":1}"#))
            }
        }
        add(now.addingTimeInterval(-3.5 * day), "codex", 4)
        add(now.addingTimeInterval(-3.5 * day), "claude-code", 6)
        for (index, client) in clients.enumerated() {
            add(now.addingTimeInterval(-3600), client, [5, 3, 1, 4, 2, 1, 1][index])
        }
        let requests = AgentRequest.parse(lines: lines).sorted { $0.time < $1.time }
        return UsageSnapshot(requests: requests, range: .week, now: now)
    }

    private func render(_ selection: Date, scheme: ColorScheme, named name: String) throws -> CGImage {
        let snapshot = Self.snapshot
        let chart = ActivityChart(snapshot: snapshot, order: snapshot.agents.map(\.agent), metric: .requests, highlighted: nil, selection: selection)
            .frame(width: 760)
            .padding(16)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: chart)
        renderer.scale = 2
        let image = try #require(renderer.cgImage, "\(name) did not render")
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try data.write(to: URL(filePath: folder).appending(path: "\(name).png"))
        }
        return image
    }

    @Test func theTooltipRendersForTheLastAndAMiddleColumnInBothAppearances() throws {
        let last = Self.now.addingTimeInterval(-3600)
        let middle = Self.now.addingTimeInterval(-3.5 * 86_400)
        for (scheme, label) in [(ColorScheme.light, "light"), (.dark, "dark")] {
            let a = try render(last, scheme: scheme, named: "tooltip-last-\(label)")
            let b = try render(middle, scheme: scheme, named: "tooltip-middle-\(label)")
            #expect(a.width == b.width)
        }
    }
}
