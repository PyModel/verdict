import Foundation

public struct CrashReport: Identifiable, Equatable, Sendable {
    public static let folder = URL.libraryDirectory.appending(path: "Logs/DiagnosticReports")
    public static let processes = ["Verdict", "llama-server"]
    static let bundleID = "com.pymodel.verdict"
    static let frameLimit = 12
    static let symbolLimit = 160

    public let fileName: String
    public let process: String
    public let version: String
    public let osVersion: String
    public let timestamp: String
    public let modified: Date
    public let exception: String
    public let termination: String?
    public let frames: [String]
    let isVerdict: Bool

    public var id: String { fileName }

    public var summary: String {
        var lines = [
            "Process: \(process) \(version)",
            "Time: \(timestamp)",
            "OS: \(osVersion)",
            "Exception: \(exception)",
        ]
        if let termination { lines.append("Termination: \(termination)") }
        lines.append("Crashed thread:")
        lines += frames.enumerated().map { "\($0.offset)  \($0.element)" }
        return lines.joined(separator: "\n")
    }

    public static func parse(_ data: Data, fileName: String, modified: Date) throws -> CrashReport {
        guard let newline = data.firstIndex(of: 0x0A) else { throw CrashReportError.unreadable }
        let header = try JSONDecoder().decode(Header.self, from: data[..<newline])
        let body = try JSONDecoder().decode(Body.self, from: data[data.index(after: newline)...])
        let images = body.usedImages ?? []
        let threads = body.threads ?? []
        let faulting = body.faultingThread ?? 0
        let frames = threads.indices.contains(faulting) ? threads[faulting].frames ?? [] : []
        let lines = frames.prefix(frameLimit).map { frame in
            let image = frame.imageIndex.flatMap { images.indices.contains($0) ? images[$0].name : nil } ?? "???"
            let symbol = frame.symbol.map { String($0.prefix(symbolLimit)) } ?? "offset \(frame.imageOffset ?? 0)"
            return "\(image)  \(symbol)"
        }
        let exception = [body.exception?.type, body.exception?.signal, body.exception?.subtype]
            .compactMap(\.self)
            .joined(separator: " · ")
        return CrashReport(
            fileName: fileName,
            process: body.procName ?? header.name ?? header.appName ?? "unknown",
            version: [header.appVersion, header.buildVersion.map { "(\($0))" }].compactMap(\.self).joined(separator: " "),
            osVersion: header.osVersion ?? "unknown",
            timestamp: header.timestamp ?? "unknown",
            modified: modified,
            exception: exception.isEmpty ? "unknown" : exception,
            termination: body.termination?.indicator,
            frames: Array(lines),
            isVerdict: header.bundleID == bundleID || (body.procName == "llama-server" && (body.parentProc == "Verdict"
                || (body.procPath?.contains("/Verdict.app/Contents/MacOS/") ?? false)))
        )
    }

    public static func find(in folder: URL = folder, after cutoff: Date?) -> [CrashReport] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        return files.compactMap { url -> CrashReport? in
            let name = url.lastPathComponent
            guard url.pathExtension == "ips", processes.contains(where: { name.hasPrefix("\($0)-") }) else { return nil }
            guard let modified = try? url.resourceValues(forKeys: keys).contentModificationDate else { return nil }
            if let cutoff, modified <= cutoff { return nil }
            guard let data = try? Data(contentsOf: url) else { return nil }
            guard let report = try? parse(data, fileName: name, modified: modified), report.isVerdict else { return nil }
            return report
        }
        .sorted { $0.modified > $1.modified }
    }

    private struct Header: Decodable {
        let appName: String?
        let name: String?
        let appVersion: String?
        let buildVersion: String?
        let osVersion: String?
        let timestamp: String?
        let bundleID: String?

        enum CodingKeys: String, CodingKey {
            case appName = "app_name"
            case name
            case appVersion = "app_version"
            case buildVersion = "build_version"
            case osVersion = "os_version"
            case timestamp
            case bundleID
        }
    }

    private struct Body: Decodable {
        let procName: String?
        let procPath: String?
        let parentProc: String?
        let exception: Exception?
        let termination: Termination?
        let faultingThread: Int?
        let threads: [Thread]?
        let usedImages: [Image]?
    }

    private struct Exception: Decodable {
        let type: String?
        let signal: String?
        let subtype: String?
    }

    private struct Termination: Decodable {
        let indicator: String?
    }

    private struct Thread: Decodable {
        let frames: [Frame]?
    }

    private struct Frame: Decodable {
        let imageIndex: Int?
        let imageOffset: Int?
        let symbol: String?
    }

    private struct Image: Decodable {
        let name: String?
    }
}
