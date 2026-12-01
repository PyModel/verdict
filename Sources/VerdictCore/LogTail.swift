import Foundation

public enum LogTail {
    public static let defaultLimit = 256_000

    public static func read(_ url: URL, limit: Int = defaultLimit) async throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        let start = size > UInt64(limit) ? size - UInt64(limit) : 0
        try handle.seek(toOffset: start)
        let data = try handle.readToEnd() ?? Data()
        let text = String(decoding: data, as: UTF8.self)
        guard start > 0, let firstBreak = text.firstIndex(of: "\n") else { return text }
        return String(text[text.index(after: firstBreak)...])
    }
}
