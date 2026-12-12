import Darwin
import Foundation
import VerdictDomain

public enum MacModelResources {
    public static var pressure: MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout.size(ofValue: level)
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .unknown }
        return MemoryPressure(rawValue: level) ?? .unknown
    }

    @concurrent
    public static func capacities(for folders: [ModelRelease: URL]) async -> [ModelCapacity] {
        var result: [ModelCapacity] = []
        for (release, folder) in folders where !Task.isCancelled {
            let missing = release.files.filter { !FileModelStorage.hasExpectedSize(folder.appending(path: $0.name), $0) }
            let bytes = missing.reduce(into: Int64(0)) { $0 += $1.size }
            let needed = release.isDownloadable ? FileModelStorage.requiredDownloadSpace(bytes) : bytes
            result.append(ModelCapacity(
                release: release,
                requiredDiskBytes: needed,
                availableDiskBytes: needed == 0 ? nil : availableDiskBytes(at: folder)
            ))
        }
        return result
    }

    private static func availableDiskBytes(at folder: URL) -> Int64? {
        guard folder.isFileURL else { return nil }
        var url = folder.standardizedFileURL
        while true {
            do {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .volumeAvailableCapacityForImportantUsageKey])
                return values.isDirectory == true ? values.volumeAvailableCapacityForImportantUsage : nil
            } catch CocoaError.fileReadNoSuchFile {
                let parent = url.deletingLastPathComponent()
                guard parent.path != url.path else { return nil }
                url = parent
            } catch {
                return nil
            }
        }
    }
}
