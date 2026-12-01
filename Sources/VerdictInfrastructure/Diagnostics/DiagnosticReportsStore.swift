import Foundation
import VerdictDomain

public struct DiagnosticReportsStore: CrashReportStore {
    public let folder: URL

    public init(folder: URL = AppPaths.standard.diagnosticReportsDirectory) {
        self.folder = folder
    }

    public func findReports(after cutoff: Date?) -> [CrashReport] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        return files.compactMap { url -> CrashReport? in
            let name = url.lastPathComponent
            guard url.pathExtension == "ips", CrashReport.processes.contains(where: { name.hasPrefix("\($0)-") }) else { return nil }
            guard let modified = try? url.resourceValues(forKeys: keys).contentModificationDate else { return nil }
            if let cutoff, modified <= cutoff { return nil }
            guard let data = try? Data(contentsOf: url) else { return nil }
            guard let report = try? CrashReport.parse(data, fileName: name, modified: modified), report.isVerdict else { return nil }
            return report
        }
        .sorted { $0.modified > $1.modified }
    }
}
