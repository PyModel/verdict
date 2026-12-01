import Darwin
import Foundation

public enum LogFileRotator {
    public static let defaultLimit: Int64 = 10_000_000

    public static func open(at url: URL, limit: Int64 = defaultLimit) throws -> FileHandle {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rotationFailure = rotate(at: url, beyond: limit)
        let path = url.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        if let rotationFailure {
            try handle.write(contentsOf: Data("Verdict: \(rotationFailure)\n".utf8))
        }
        return handle
    }

    public static func rotate(at url: URL, beyond limit: Int64) -> String? {
        let path = url.path(percentEncoded: false)
        let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber
        guard let size, size.int64Value > limit else { return nil }
        let previous = url.appendingPathExtension("1").path(percentEncoded: false)
        guard rename(path, previous) == 0 else {
            return "could not rotate the log (errno \(errno)), it keeps growing"
        }
        return nil
    }
}
