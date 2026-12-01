import Foundation
import Testing
import VerdictDomain
@testable import VerdictInfrastructure

struct URLSessionCrashTelemetryTests {
    static let ips = """
    {"app_name":"Verdict","timestamp":"2026-11-30 20:35:51.00 -0500","app_version":"0.1.0","build_version":"19","os_version":"macOS 27.2.1 (26B131)","bundleID":"com.pymodel.verdict","name":"Verdict","incident_id":"060633F2"}
    {"procName":"Verdict","procPath":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict","crashReporterKey":"SECRET-DEVICE-KEY","userID":501,"exception":{"type":"EXC_BAD_ACCESS","signal":"SIGSEGV","subtype":"KERN_PROTECTION_FAILURE at 0x16afdbea0"},"termination":{"indicator":"Segmentation fault: 11"},"faultingThread":1,"threads":[{"frames":[{"imageIndex":0,"imageOffset":1,"symbol":"main"}]},{"frames":[{"imageIndex":1,"imageOffset":55124,"symbol":"swift::SubstGenericParametersFromMetadata::setup() const"}]}],"usedImages":[{"name":"Verdict","path":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict"},{"name":"libswiftCore.dylib","path":"/usr/lib/swift/libswiftCore.dylib"}]}
    """

    static func crash() throws -> CrashReport {
        try CrashReport.parse(Data(ips.utf8), fileName: "Verdict-2026-11-30-203551.ips", modified: .now)
    }

    @Test func sendsOnlyTheCrashSummaryAndReturnsTheIssueLink() async throws {
        let (session, url) = StubProtocol.session(replying: 201, body: #"{"issue":"https://github.com/PyModel/verdict/issues/9"}"#)
        let crash = try Self.crash()

        let issue = try await URLSessionCrashTelemetry(session: session, endpoint: url).send(crash)

        #expect(issue?.absoluteString == "https://github.com/PyModel/verdict/issues/9")
        let request = try #require(StubProtocol.lastRequest(to: url))
        #expect(request.httpMethod == "POST")
        let sent = try JSONDecoder().decode(CrashPayload.self, from: #require(request.httpBody))
        #expect(sent == CrashPayload(crash))
        let text = String(decoding: try #require(request.httpBody), as: UTF8.self)
        #expect(!text.contains("/Users"))
        #expect(!text.contains("SECRET-DEVICE-KEY"))
    }

    @Test func aRefusedReportThrows() async throws {
        let (session, url) = StubProtocol.session(replying: 503, body: "{}")
        await #expect(throws: CrashTelemetryError.rejected(503)) {
            try await URLSessionCrashTelemetry(session: session, endpoint: url).send(try Self.crash())
        }
    }

    @Test(arguments: [
        "file:///Applications/Terminal.app",
        "http://github.com/PyModel/verdict/issues/9",
        "https://example.com/issues/9",
        "x-custom://open",
    ])
    func anIssueLinkOutsideGitHubIsDropped(link: String) async throws {
        let (session, url) = StubProtocol.session(replying: 201, body: #"{"issue":"\#(link)"}"#)
        #expect(try await URLSessionCrashTelemetry(session: session, endpoint: url).send(try Self.crash()) == nil)
    }
}
