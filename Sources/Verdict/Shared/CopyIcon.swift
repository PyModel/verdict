import SwiftUI

struct CopyIcon: View {
    let isCopied: Bool

    var body: some View {
        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel(isCopied ? "Copied" : "Copy")
    }
}
