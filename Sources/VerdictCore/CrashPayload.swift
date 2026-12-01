public struct CrashPayload: Codable, Equatable, Sendable {
    public let process: String
    public let version: String
    public let osVersion: String
    public let exception: String
    public let termination: String?
    public let frames: [String]

    public init(_ report: CrashReport) {
        process = report.process
        version = report.version
        osVersion = report.osVersion
        exception = report.exception
        termination = report.termination
        frames = report.frames
    }
}
