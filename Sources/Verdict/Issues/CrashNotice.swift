import SwiftUI
import VerdictDomain

struct CrashNotice: View {
    let crash: CrashReport

    var body: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(crash.process) quit unexpectedly")
                        .font(.headline)
                    Text("\(crash.timestamp) · \(crash.exception)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }
}
