public enum MemoryPressure: Int32, Sendable {
    case unknown = 0
    case normal = 1
    case elevated = 2
    case critical = 4
}

public struct ModelCapacity: Equatable, Sendable {
    public let release: ModelRelease
    public let requiredDiskBytes: Int64
    public let availableDiskBytes: Int64?

    public init(release: ModelRelease, requiredDiskBytes: Int64, availableDiskBytes: Int64?) {
        self.release = release
        self.requiredDiskBytes = requiredDiskBytes
        self.availableDiskBytes = availableDiskBytes
    }

    public var hasSpace: Bool? {
        guard requiredDiskBytes > 0 else { return true }
        return availableDiskBytes.map { $0 >= requiredDiskBytes }
    }

    public static func suggestion(
        from options: [Self],
        physicalMemory: UInt64,
        pressure: MemoryPressure
    ) -> ModelRelease? {
        let candidates = options.filter {
            $0.hasSpace == true && ($0.requiredDiskBytes == 0 || $0.release.isDownloadable)
                && $0.release.memoryFit(forPhysicalMemory: physicalMemory) != .insufficient
        }
        if pressure == .critical { return nil }
        if pressure == .elevated {
            return candidates.min { $0.release.minimumMemoryBytes < $1.release.minimumMemoryBytes }?.release
        }
        let fits = candidates.filter { $0.release.memoryFit(forPhysicalMemory: physicalMemory) == .recommended }
        let preferred = fits.isEmpty ? candidates : fits
        let installed = preferred.filter { $0.requiredDiskBytes == 0 }
        return (installed.isEmpty ? preferred : installed)
            .max { $0.release.minimumMemoryBytes < $1.release.minimumMemoryBytes }?.release
    }
}
