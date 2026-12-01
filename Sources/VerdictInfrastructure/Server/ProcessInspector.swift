import Darwin
import Foundation

public enum ProcessInspector {
    public static func physicalMemoryBytes(of pid: pid_t) -> UInt64? {
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        return status == 0 ? usage.ri_phys_footprint : nil
    }

    public static func parentPID(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    public static func executablePath(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        let path = String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return URL(filePath: path).resolvingSymlinksInPath().path(percentEncoded: false)
    }

    public static func stopLeftoverServer(recordedIn pidFile: URL, executable: URL, gracePeriod: Duration) {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0
        else { return }
        guard executablePath(of: pid) == executable.resolvingSymlinksInPath().path(percentEncoded: false) else {
            try? FileManager.default.removeItem(at: pidFile)
            return
        }
        guard parentPID(of: pid) == 1 else { return }
        try? FileManager.default.removeItem(at: pidFile)
        kill(pid, SIGTERM)
        let deadline = ContinuousClock.now + gracePeriod
        while kill(pid, 0) == 0, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if kill(pid, 0) == 0 {
            kill(pid, SIGKILL)
        }
    }
}
