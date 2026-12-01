import SwiftUI

extension ToolbarContent {
    @ToolbarContentBuilder
    func standalone() -> some ToolbarContent {
        if #available(macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}
