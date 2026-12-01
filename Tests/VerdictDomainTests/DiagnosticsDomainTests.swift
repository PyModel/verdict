import Foundation
import Testing
@testable import VerdictDomain

struct DiagnosticsDomainTests {
    static let ips = """
    {"app_name":"Verdict","timestamp":"2026-11-30 20:35:51.00 -0500","app_version":"0.1.0","build_version":"19","os_version":"macOS 27.2.1 (26B131)","bundleID":"com.pymodel.verdict","name":"Verdict","incident_id":"060633F2"}
    {"procName":"Verdict","procPath":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict","crashReporterKey":"SECRET-DEVICE-KEY","userID":501,"exception":{"type":"EXC_BAD_ACCESS","signal":"SIGSEGV","subtype":"KERN_PROTECTION_FAILURE at 0x16afdbea0"},"termination":{"indicator":"Segmentation fault: 11"},"faultingThread":1,"threads":[{"frames":[{"imageIndex":0,"imageOffset":1,"symbol":"main"}]},{"frames":[{"imageIndex":1,"imageOffset":55124,"symbol":"swift::SubstGenericParametersFromMetadata::setup() const"},{"imageIndex":2,"imageOffset":3574132,"symbol":"NSViewResponder.focusItem.getter"},{"imageIndex":0,"imageOffset":4096}]}],"usedImages":[{"name":"Verdict","path":"/Users/someone/Projects/Verdict/build/Verdict.app/Contents/MacOS/Verdict"},{"name":"libswiftCore.dylib","path":"/usr/lib/swift/libswiftCore.dylib"},{"name":"SwiftUI","path":"/System/Library/Frameworks/SwiftUI.framework/SwiftUI"}]}
    """

    static func crash() throws -> CrashReport {
        try CrashReport.parse(Data(ips.utf8), fileName: "Verdict-2026-11-30-203551.ips", modified: .now)
    }

    @Test func serverLinesSplitIntoTimeLevelSourceAndMessage() {
        let lines = LogLine.parse(Data("""
        0.02.971.731 I srv  server_on_li: listening on http://127.0.0.1:8080
        0.02.622.979 W load_hparams: if you encounter problems with accuracy

        0.01.192.867 I cmn          init: llama threadpool init, n_threads = 6
        3.36.923.478 E srv    operator(): got exception
        """.utf8))
        #expect(lines.count == 4)
        #expect(lines[0] == LogLine(id: 0, time: "0.02.971.731", level: .info, source: "srv", message: "server_on_li: listening on http://127.0.0.1:8080"))
        #expect(lines[1].level == .warning)
        #expect(lines[1].source == nil)
        #expect(lines[2].source == "cmn")
        #expect(lines[3].level == .error)
        #expect(LogLevelFilter.warnings.includes(lines[1]))
        #expect(LogLevelFilter.warnings.includes(lines[3]))
        #expect(!LogLevelFilter.errors.includes(lines[1]))
    }

    @Test func otherLinesKeepTheirTextWithoutALevel() {
        let lines = LogLine.parse(Data("ggml_metal_init: found device\n".utf8))
        #expect(lines == [LogLine(id: 0, time: nil, level: nil, source: nil, message: "ggml_metal_init: found device")])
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

    @Test func theIssueLinkCarriesTitleAndBodyForGitHub() throws {
        let report = IssueReport(category: .crash(try Self.crash()), title: "Quit while typing", details: "Typed in Gate.", diagnostics: "Verdict 0.1.0")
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
        let report = IssueReport(category: IssueCategory(kind: .bug, crash: try Self.crash()), title: "Bug: port resets")
        #expect(report.fullTitle == "Bug: port resets")
        #expect(!report.body.contains("EXC_BAD_ACCESS"))
        #expect(report.body.contains("_No description._"))
    }

    @Test func theIssueLinkStaysUnderGitHubsLengthLimitWhenEncodingGrowsTheText() throws {
        let wide = String(repeating: "<é>&👍 ", count: 2_000)
        let report = IssueReport(category: .bug, title: "C++ & friends", details: wide, diagnostics: wide)
        let url = report.newIssueURL(repository: URL(string: "https://github.com/PyModel/verdict")!)

        #expect(url.absoluteString.utf8.count <= IssueReport.urlLimit)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.percentEncodedQuery?.contains("C%2B%2B%20%26%20friends") == true)
        let body = try #require(components.queryItems?.first { $0.name == "body" }?.value)
        #expect(body.hasSuffix("_Report shortened to fit._"))
        #expect(body.hasPrefix("### Description"))
    }

    @Test func aLongReportIsShortenedAndItsCodeBlockClosed() {
        let report = IssueReport(category: .bug, title: "x", details: "short", diagnostics: String(repeating: "line\n", count: 3_000))
        let fence = String(repeating: "`", count: 3)

        #expect(report.body.count <= IssueReport.bodyLimit)
        #expect(report.body.hasSuffix("_Report shortened to fit._"))
        #expect(report.body.components(separatedBy: fence).count % 2 == 1)
    }

    @Test func updateConfigurationChecksBundleKeyAndFeed() {
        let app = URL(filePath: "/Applications/Verdict.app")
        let feed = "https://verdict.pymodel.com/appcast.xml"
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": feed], bundleURL: app)?.feedURL == UpdateConfiguration.feedURL)
        #expect(UpdateConfiguration(info: ["SUFeedURL": feed], bundleURL: app) == nil)
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": " ", "SUFeedURL": feed], bundleURL: app) == nil)
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": feed], bundleURL: URL(filePath: "/tmp/Verdict")) == nil)
        #expect(UpdateConfiguration(info: nil, bundleURL: app) == nil)
        for badFeed in [
            "http://verdict.pymodel.com/appcast.xml",
            "https://verdict.pymodel.com.evil.example/appcast.xml",
            "https://github.com/PyModel/verdict/releases/latest/download/appcast.xml",
        ] {
            #expect(UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": badFeed], bundleURL: app) == nil)
        }
    }

    @Test func aFourLetterSourceFollowedByOneSpaceIsStillItsSource() {
        let lines = LogLine.parse(Data("""
        0.10.177.845 I slot launch_slot_: id  0 | task 0 | processing task
        0.10.177.900 W some message without a source
        """.utf8))
        #expect(lines[0].source == "slot")
        #expect(lines[0].message == "launch_slot_: id  0 | task 0 | processing task")
        #expect(lines[1].source == nil)
        #expect(lines[1].message == "some message without a source")
    }

    @Test func aLongDescriptionIsShortenedSoTheCrashAndEnvironmentStay() throws {
        let report = IssueReport(category: .crash(try Self.crash()), title: "x", details: String(repeating: "word ", count: 3_000), diagnostics: "Verdict 0.1.0")
        let body = report.body
        #expect(body.count <= IssueReport.bodyLimit)
        #expect(body.contains("_Description shortened to fit._"))
        #expect(body.contains("EXC_BAD_ACCESS"))
        #expect(body.hasSuffix("Verdict 0.1.0\n```"))
    }

    @Test func aVeryLongTitleIsCutSoTheLinkStillFits() {
        let stacked = String(repeating: "e" + String(repeating: "\u{301}", count: 40), count: 300)
        let report = IssueReport(category: .bug, title: stacked, details: "x")
        let url = report.newIssueURL(repository: URL(string: "https://github.com/PyModel/verdict")!)
        #expect(url.absoluteString.utf8.count <= IssueReport.urlLimit)
    }
}
