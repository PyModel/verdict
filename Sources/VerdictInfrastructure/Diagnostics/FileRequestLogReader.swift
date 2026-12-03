import Darwin
import Foundation
import VerdictDomain

public struct FileRequestLogReader: RequestLogReader {
    public static let defaultLimit: Int64 = 5_000_000

    public let fileURL: URL
    private let limit: Int64

    public init(fileURL: URL, limit: Int64 = defaultLimit) {
        self.fileURL = fileURL
        self.limit = limit
    }

    public var previousFileURL: URL {
        fileURL.deletingLastPathComponent().appending(path: fileURL.lastPathComponent + ".1")
    }

    public func readRequestsIfChanged(since previous: LogStamp?) throws -> RequestLogReadResult? {
        if let failure = LogFileRotator.rotate(at: fileURL, beyond: limit) {
            throw RequestLogError.rotationFailed(failure)
        }
        let stamp: LogStamp
        do {
            stamp = try FileLogReader.stamp(of: fileURL)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            stamp = LogStamp(fileNumber: 0, size: 0, modified: nil)
        }
        guard stamp != previous else { return nil }
        let older = try Self.lines(of: previousFileURL)
        let current = try Self.lines(of: fileURL)
        let requests = AgentRequest.parse(lines: older) + AgentRequest.parse(lines: current, firstID: older.count)
        return RequestLogReadResult(stamp: stamp, requests: requests)
    }

    public func clearRequests() throws {
        for url in [previousFileURL, fileURL] {
            if unlink(url.path(percentEncoded: false)) != 0 && errno != ENOENT {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }

    private static func lines(of url: URL) throws -> [Substring] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return []
        }
        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        if !text.hasSuffix("\n") {
            lines.removeLast()
        }
        return lines
    }
}

public enum RequestLogError: LocalizedError, Equatable {
    case rotationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .rotationFailed(let reason): "The request log is full and Verdict \(reason)."
        }
    }
}
