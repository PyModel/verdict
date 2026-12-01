import AppKit

enum AboutPanel {
    static let repositoryURL = URL(string: "https://github.com/PyModel/verdict")!

    @MainActor
    static func show() {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
    }

    private static var credits: NSAttributedString {
        let body: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let text = NSMutableAttributedString(
            string: "Made by PyModel LLC.\nRuns the decision model on this Mac with llama.cpp (MIT).\nAgent icons from LobeHub (MIT).\n",
            attributes: body
        )
        var link = body
        link[.link] = repositoryURL
        text.append(NSAttributedString(string: "github.com/PyModel/verdict", attributes: link))
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
        return text
    }
}
