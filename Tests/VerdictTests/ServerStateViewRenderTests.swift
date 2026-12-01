import AppKit
import SwiftUI
import Testing
import VerdictDomain
@testable import Verdict

@MainActor
struct ServerStateViewRenderTests {
    static let states: [(String, ServerState)] = [
        ("ready-images", .ready(images: true)),
        ("ready-text", .ready(images: false)),
        ("loading", .loading),
        ("restarting", .restarting(attempt: 2, of: 3)),
        ("failed", .failed("llama-server did not answer on port 8012 for 2 minutes, so Verdict stopped it. See the server log.")),
        ("stopped", .stopped),
    ]

    static let width: CGFloat = 560

    @Test func localServerRowLeadsAFailureWithFailed() {
        #expect(LocalServerRow.statusLine(for: .failed("Port 8080 is in use.")) == "Failed: Port 8080 is in use.")
        #expect(LocalServerRow.statusLine(for: .ready(images: false), asleep: true).hasPrefix("Sleeping"))
        #expect(LocalServerRow.statusLine(for: .loading, asleep: true) == ServerState.loading.summary)
        for (name, state) in Self.states where name != "failed" {
            #expect(LocalServerRow.statusLine(for: state) == state.summary)
        }
    }

    private func render(_ view: some View, named name: String) throws -> CGImage {
        let renderer = ImageRenderer(content: view.frame(width: Self.width).padding(8).background(Color(nsColor: .windowBackgroundColor)))
        renderer.scale = 2
        let image = try #require(renderer.cgImage, "\(name) did not render")
        if let folder = ProcessInfo.processInfo.environment["VERDICT_RENDER_DIR"] {
            let url = URL(filePath: folder).appending(path: "\(name).png")
            let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try data.write(to: url)
        }
        return image
    }

    @Test func everyServerStateRendersInTheStatusCardAndRows() throws {
        for (name, state) in Self.states {
            let card = try render(ServerStatusCard(state: state, configError: nil, restart: {}), named: "card-\(name)")
            #expect(card.width == Int((Self.width + 16) * 2))
            _ = try render(LocalServerRow(state: state, restart: {}), named: "row-\(name)")
            _ = try render(PanelHeader(state: state, url: URL(filePath: "/")), named: "header-\(name)")
        }
    }

    @Test func aLongFailureAndANoticeWrapInsteadOfWideningTheCard() throws {
        let short = try render(ServerStatusCard(state: .stopped, configError: nil, restart: {}), named: "card-short")
        let long = try render(
            ServerStatusCard(
                state: Self.states[4].1,
                configError: "Still loading after 3 minutes. Large models on slow disks can take longer; the server log shows progress.",
                restart: {}
            ),
            named: "card-failed-with-notice"
        )
        #expect(long.width == short.width)
        #expect(long.height > short.height)
    }
}
