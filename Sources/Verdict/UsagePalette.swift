import SwiftUI

enum UsagePalette {
    private static let colors: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .yellow, .indigo]

    static func color(at index: Int) -> Color {
        colors[index % colors.count]
    }
}
