import SwiftUI

struct InputBoxModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(DashboardMetrics.small)
            .background(.quinary, in: .rect(cornerRadius: DashboardMetrics.fieldCornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DashboardMetrics.fieldCornerRadius)
                    .strokeBorder(.separator)
            }
    }
}

extension View {
    func inputBox() -> some View {
        modifier(InputBoxModifier())
    }
}
