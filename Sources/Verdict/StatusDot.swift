import SwiftUI

struct StatusDot: View {
    let title: String
    let color: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        }
        .labelStyle(.titleAndIcon)
    }
}
