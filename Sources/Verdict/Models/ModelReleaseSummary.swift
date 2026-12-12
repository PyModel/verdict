import SwiftUI
import VerdictDomain

struct ModelReleaseSummary: View {
    let release: ModelRelease
    let physicalMemory: UInt64
    @Environment(\.modelAdvice) private var advice

    private var fit: MemoryFit {
        release.memoryFit(forPhysicalMemory: physicalMemory)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: DashboardMetrics.small) {
                Text(release.name)
                    .font(.headline)
                if advice.suggestion == release {
                    Text("Suggested")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.tint.opacity(0.10), in: .capsule)
                        .help(advice.reason)
                }
                if fit == .supported {
                    Text("Limited RAM")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if fit == .insufficient {
                    Text("\(release.minimumMemoryLabel)+ RAM")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Text("\(release.summary) · \(release.downloadSize.formatted(.byteCount(style: .file)))")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
