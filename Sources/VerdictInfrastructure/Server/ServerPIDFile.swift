import Darwin
import Foundation
import os

struct ServerPIDFile: Sendable {
    let url: URL

    private static let ownership = OSAllocatedUnfairLock()

    func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    func record(_ pid: pid_t) throws {
        try Self.ownership.withLock {
            try Data("\(pid)\n".utf8).write(to: url, options: .atomic)
        }
    }

    func recordedPID() -> pid_t? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 0
        else { return nil }
        return pid
    }

    func remove(ifRecording pid: pid_t) {
        Self.ownership.withLock {
            guard recordedPID() == pid else { return }
            try? FileManager.default.removeItem(at: url)
        }
    }

    func reclaimLeftoverServer(executable: URL, gracePeriod: Duration) {
        guard let pid = recordedPID() else { return }
        guard let path = ProcessInspector.executablePath(of: pid),
              ProcessInspector.isSameServerBinary(runningAt: path, as: executable)
        else {
            remove(ifRecording: pid)
            return
        }
        guard ProcessInspector.parentPID(of: pid) == 1 else { return }
        ProcessInspector.terminate(pid, gracePeriod: gracePeriod) { ProcessInspector.isAlive(pid) }
        remove(ifRecording: pid)
    }
}
