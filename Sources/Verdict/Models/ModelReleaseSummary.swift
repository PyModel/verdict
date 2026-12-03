import SwiftUI
import VerdictDomain

struct ModelReleaseSummary: View {
    let release: ModelRelease
    let physicalMemory: UInt64

    private var fit: MemoryFit {
        release.memoryFit(forPhysicalMemory: physicalMemory)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: DashboardMetrics.small) {
                Text(release.name)
                    .font(.headline)
                if release.id == ModelRelease.deciderFlash.id {
                    Text("Recommended")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.tint.opacity(0.10), in: .capsule)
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
