import SwiftUI
import VerdictApplication
import VerdictDomain
import VerdictInfrastructure

struct ModelAdvice: Equatable {
    var capacities: [ModelCapacity] = []
    var pressure: MemoryPressure = .unknown
    var suggestion: ModelRelease?

    var reason: String {
        if pressure == .elevated { return "Memory pressure is elevated. Prefer the smallest model." }
        if capacities.contains(where: { $0.release == suggestion && $0.requiredDiskBytes == 0 }) {
            return "Already on this Mac and within its memory budget."
        }
        return "This Mac has enough memory and disk space for this model."
    }
}

extension EnvironmentValues {
    @Entry var modelAdvice = ModelAdvice()
}

struct ModelCapacityMonitor: ViewModifier {
    let model: ModelOnboardingModel
    @State private var advice = ModelAdvice()

    private struct Check: Equatable {
        let folders: [ModelRelease: URL]
        let installed: [ModelRelease]
    }

    func body(content: Content) -> some View {
        let check = model.isBusy ? nil : Check(
            folders: Dictionary(uniqueKeysWithValues: model.releases.map { ($0, model.folder(for: $0)) }),
            installed: model.releases(in: [.inUse, .onDisk])
        )
        content
            .environment(\.modelAdvice, advice)
            .task(id: check) {
                advice = ModelAdvice()
                guard let check else { return }
                while !Task.isCancelled {
                    let capacities = await MacModelResources.capacities(for: check.folders)
                    guard !Task.isCancelled else { return }
                    let pressure = MacModelResources.pressure
                    let suggestion = ModelCapacity.suggestion(
                        from: capacities, physicalMemory: model.physicalMemoryBytes, pressure: pressure
                    )
                    advice = ModelAdvice(capacities: capacities, pressure: pressure, suggestion: suggestion)
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
            }
    }
}

struct ModelCapacityView: View {
    let model: ModelOnboardingModel
    @Environment(\.modelAdvice) private var advice

    private var memoryDetail: String {
        let release = model.selectedRelease
        let suggested = release.recommendedMemoryBytes.formatted(.byteCount(style: .memory))
        return release.minimumMemoryBytes == release.recommendedMemoryBytes
            ? "\(suggested) RAM needed"
            : "\(release.minimumMemoryLabel) RAM minimum · \(suggested) suggested"
    }

    private var defaults: String {
        let release = model.selectedRelease
        let runtime = release.runtimeDefaults(forPhysicalMemory: model.physicalMemoryBytes)
        return "\(runtime.sizes.tokensPerRequest.formatted()) tokens per request · \(runtime.kvCacheType.title) cache by default"
    }

    private var memoryHelp: String {
        let sample: String
        switch model.selectedRelease.id {
        case ModelRelease.clef2Q4.id: sample = "21.73"
        case ModelRelease.clef2Q8.id: sample = "31.64"
        default: return "These estimates cover the model, macOS and room for requests. Larger inputs need more memory."
        }
        return "The largest memory sample after a request was \(sample) GiB on a 128 GB M5 Max. Peak usage can be higher."
    }

    var body: some View {
        let release = model.selectedRelease
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            Text(memoryDetail)
                .help(memoryHelp)
            Text(defaults)
            if !model.isBusy {
                if let capacity = advice.capacities.first(where: { $0.release == release }), capacity.requiredDiskBytes > 0 {
                    diskDetail(capacity)
                }
                if advice.pressure == .critical {
                    Label("Memory pressure is high. Close other apps before loading a model.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else if advice.pressure == .elevated {
                    Text(advice.reason).foregroundStyle(.orange)
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func diskDetail(_ capacity: ModelCapacity) -> some View {
        let required = capacity.requiredDiskBytes.formatted(.byteCount(style: .file))
        let available = capacity.availableDiskBytes.map { $0.formatted(.byteCount(style: .file)) }
        if capacity.hasSpace == false, let available {
            Label("Not enough disk space. \(required) needed, \(available) available.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        } else {
            Text("\(required) disk space needed · \(available.map { "\($0) available" } ?? "Available space unknown")")
        }
    }
}

struct ModelMemoryRow: View {
    let supervisor: ServerSupervisor

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let pressure = MacModelResources.pressure
            ControlRow("Unified memory", detail: usage) {
                switch pressure {
                case .normal: Text("Normal pressure").foregroundStyle(.secondary)
                case .elevated: Text("Elevated pressure").foregroundStyle(.orange)
                case .critical: Text("High pressure").foregroundStyle(.red)
                case .unknown: Text("Pressure unavailable").foregroundStyle(.secondary)
                }
            }
        }
    }

    private var usage: String {
        let total = supervisor.physicalMemoryBytes.formatted(.byteCount(style: .memory))
        if supervisor.isAsleep { return "\(total) installed · Model unloaded while idle" }
        guard let used = supervisor.serverMemoryBytes else { return "\(total) installed" }
        return "\(total) installed · \(used.formatted(.byteCount(style: .memory))) used by the server"
    }
}
