import Foundation
import Testing
@testable import VerdictCore

struct IssueReportTests {
    static let ips = """
    {"app_name":"Verdict","timestamp":"2026-11-30 20:35:51.00 -0500","app_version":"0.1.0","build_version":"19","os_version":"macOS 27.2.1 (26B131)","bundleID":"com.pymodel.verdict","name":"Verdict","incident_id":"060633F2"}
    {"procName":"Verdict","procPath":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict","crashReporterKey":"SECRET-DEVICE-KEY","userID":501,"exception":{"type":"EXC_BAD_ACCESS","signal":"SIGSEGV","subtype":"KERN_PROTECTION_FAILURE at 0x16afdbea0"},"termination":{"indicator":"Segmentation fault: 11"},"faultingThread":1,"threads":[{"frames":[{"imageIndex":0,"imageOffset":1,"symbol":"main"}]},{"frames":[{"imageIndex":1,"imageOffset":55124,"symbol":"swift::SubstGenericParametersFromMetadata::setup() const"},{"imageIndex":2,"imageOffset":3574132,"symbol":"NSViewResponder.focusItem.getter"},{"imageIndex":0,"imageOffset":4096}]}],"usedImages":[{"name":"Verdict","path":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict"},{"name":"libswiftCore.dylib","path":"/usr/lib/swift/libswiftCore.dylib"},{"name":"SwiftUI","path":"/System/Library/Frameworks/SwiftUI.framework/SwiftUI"}]}
    """

    static func crash() throws -> CrashReport {
        try CrashReport.parse(Data(ips.utf8), fileName: "Verdict-2026-11-30-203551.ips", modified: .now)
    }

    @Test func aCrashReportKeepsTheFaultingStackWithoutPathsOrDeviceIDs() throws {
        let crash = try Self.crash()

        #expect(crash.process == "Verdict")
        #expect(crash.version == "0.1.0 (19)")
        #expect(crash.exception == "EXC_BAD_ACCESS · SIGSEGV · KERN_PROTECTION_FAILURE at 0x16afdbea0")
        #expect(crash.termination == "Segmentation fault: 11")
        #expect(crash.frames == [
            "libswiftCore.dylib  swift::SubstGenericParametersFromMetadata::setup() const",
            "SwiftUI  NSViewResponder.focusItem.getter",
            "Verdict  offset 4096",
        ])
        #expect(!crash.summary.contains("/Users"))
        #expect(!crash.summary.contains("SECRET-DEVICE-KEY"))
    }

    @Test func onlyNewVerdictAndServerReportsAreFound() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = Date(timeIntervalSinceNow: -3600)
        let ours = #"{"procName":"llama-server","parentProc":"Verdict","threads":[]}"#
        let foreign = #"{"procName":"llama-server","parentProc":"zsh","procPath":"/Users/x/llama.cpp/build/bin/llama-server","threads":[]}"#
        let files = [
            "Verdict-old.ips": Self.ips,
            "Verdict-new.ips": Self.ips,
            "Verdict-other.ips": Self.ips.replacingOccurrences(of: "com.pymodel.verdict", with: "com.example.verdict"),
            "llama-server-ours.ips": #"{"name":"llama-server"}"# + "\n" + ours,
            "llama-server-foreign.ips": #"{"name":"llama-server"}"# + "\n" + foreign,
            "Safari-new.ips": Self.ips,
            "Verdict-new.txt": Self.ips,
        ]
        for (name, text) in files {
            let url = folder.appending(path: name)
            try Data(text.utf8).write(to: url)
            if name.contains("old") {
                try FileManager.default.setAttributes([.modificationDate: old.addingTimeInterval(-60)], ofItemAtPath: url.path(percentEncoded: false))
            }
        }

        let found = CrashReport.find(in: folder, after: old)

        #expect(Set(found.map(\.fileName)) == ["Verdict-new.ips", "llama-server-ours.ips"])
        #expect(CrashReport.find(in: folder, after: nil).count == 3)
    }

    @Test func theIssueLinkCarriesTitleAndBodyForGitHub() throws {
        let report = IssueReport(kind: .crash, title: "Quit while typing", details: "Typed in Gate.", diagnostics: "Verdict 0.1.0", crash: try Self.crash())
        let url = report.newIssueURL(repository: URL(string: "https://github.com/PyModel/verdict")!)
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(url.absoluteString.hasPrefix("https://github.com/PyModel/verdict/issues/new?"))
        #expect(items.first { $0.name == "title" }?.value == "Crash: Quit while typing")
        let body = try #require(items.first { $0.name == "body" }?.value)
        #expect(body.contains("Typed in Gate."))
        #expect(body.contains("EXC_BAD_ACCESS"))
        #expect(body.contains("Verdict 0.1.0"))
    }

    @Test func aBugReportLeavesOutTheCrashAndKeepsItsPrefixOnce() throws {
        let report = IssueReport(kind: .bug, title: "Bug: port resets", crash: try Self.crash())
        #expect(report.fullTitle == "Bug: port resets")
        #expect(!report.body.contains("EXC_BAD_ACCESS"))
        #expect(report.body.contains("_No description._"))
    }

    @Test func theIssueLinkStaysUnderGitHubsLengthLimitWhenEncodingGrowsTheText() throws {
        let wide = String(repeating: "<é>&👍 ", count: 2_000)
        let report = IssueReport(kind: .bug, title: "C++ & friends", details: wide, diagnostics: wide)
        let url = report.newIssueURL(repository: URL(string: "https://github.com/PyModel/verdict")!)

        #expect(url.absoluteString.utf8.count <= IssueReport.urlLimit)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.percentEncodedQuery?.contains("C%2B%2B%20%26%20friends") == true)
        let body = try #require(components.queryItems?.first { $0.name == "body" }?.value)
        #expect(body.hasSuffix("_Report shortened to fit._"))
        #expect(body.hasPrefix("### Description"))
    }

    @Test func aShortReportKeepsItsWholeBodyInTheLink() throws {
        let report = IssueReport(kind: .feature, title: "Dark icon", details: "Please add one.")
        let url = report.newIssueURL(repository: URL(string: "https://github.com/PyModel/verdict")!)
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "body" }?.value == report.body)
        #expect(items.first { $0.name == "title" }?.value == "Feature: Dark icon")
    }

    @Test func aLongReportIsShortenedAndItsCodeBlockClosed() {
        let report = IssueReport(kind: .bug, title: "x", details: "short", diagnostics: String(repeating: "line\n", count: 3_000))
        let fence = String(repeating: "`", count: 3)

        #expect(report.body.count <= IssueReport.bodyLimit)
        #expect(report.body.hasSuffix("_Report shortened to fit._"))
        #expect(report.body.components(separatedBy: fence).count % 2 == 1)
    }
}

struct CrashTelemetryTests {
    @Test func sendsOnlyTheCrashSummaryAndReturnsTheIssueLink() async throws {
        let (session, url) = StubProtocol.session(replying: 201, body: #"{"issue":"https://github.com/PyModel/verdict/issues/9"}"#)
        let crash = try IssueReportTests.crash()

        let issue = try await CrashTelemetry(session: session, endpoint: url).send(crash)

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
            try await CrashTelemetry(session: session, endpoint: url).send(try IssueReportTests.crash())
        }
    }
}
