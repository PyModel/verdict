import AppKit
import SwiftUI

struct AgentIcon: View {
    let name: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let image = AgentIconCache.image(name, dark: colorScheme == .dark) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "terminal")
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        }
    }
}

@MainActor
private enum AgentIconCache {
    private static var images: [String: NSImage] = [:]

    static func image(_ name: String, dark: Bool) -> NSImage? {
        let file = dark && url(for: "\(name)-dark") != nil ? "\(name)-dark" : name
        if let cached = images[file] {
            return cached
        }
        guard let url = url(for: file), let image = NSImage(contentsOf: url) else { return nil }
        images[file] = image
        return image
    }

    private static func url(for file: String) -> URL? {
        Bundle.main.url(forResource: file, withExtension: "svg", subdirectory: "AgentIcons")
    }
}
