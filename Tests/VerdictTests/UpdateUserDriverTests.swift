import AppKit
import Foundation
import Testing
@testable import Verdict

@MainActor
struct UpdateUserDriverTests {
    @Test func instantBarDrawsTheIndicatorValueAndHidesTheAnimatedBar() {
        let bar = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 200, height: 20))
        bar.isIndeterminate = false
        bar.maxValue = 1
        bar.doubleValue = 0.4
        let mirror = InstantProgressBar(source: bar)

        mirror.sync()

        #expect(mirror.fraction == 0.4)
        #expect(!mirror.isHidden)
        #expect(bar.alphaValue == 0)
        #expect(mirror.frame == bar.frame)
    }

    @Test func instantBarStepsAsideForIndeterminateProgress() {
        let bar = NSProgressIndicator(frame: .zero)
        bar.isIndeterminate = true
        let mirror = InstantProgressBar(source: bar)

        mirror.sync()

        #expect(mirror.isHidden)
        #expect(bar.alphaValue == 1)
    }

    @Test func downloadProgressReachesTheBarWithoutWaitingForAnimation() throws {
        _ = NSApplication.shared
        let host = try Self.hostBundle()
        defer { try? FileManager.default.removeItem(at: host.bundleURL) }
        let driver = UpdateUserDriver(hostBundle: host, delegate: nil)
        defer { driver.dismissUpdateInstallation() }
        let total: UInt64 = 8_000_000

        driver.showDownloadInitiated(cancellation: {})
        driver.showDownloadDidReceiveExpectedContentLength(total)
        #expect(try Self.mirror().fraction == 0)

        for _ in 0..<40 { driver.showDownloadDidReceiveData(ofLength: total / 80) }
        #expect(abs(try Self.mirror().fraction - 0.5) < 0.001)

        driver.showDownloadDidReceiveData(ofLength: total / 2)
        #expect(try Self.mirror().fraction == 1)

        driver.showDownloadDidStartExtractingUpdate()
        #expect(try Self.mirror().fraction == 0)

        driver.showExtractionReceivedProgress(1)
        driver.showReady(toInstallAndRelaunch: { _ in })
        let ready = try Self.mirror()
        #expect(ready.fraction == 1)
        #expect(!ready.isHidden)

        driver.showInstallingUpdate(withApplicationTerminated: true, retryTerminatingApplication: {})
        let installing = try Self.mirror()
        #expect(installing.isHidden)
        #expect(installing.source?.alphaValue == 1)
    }

    @Test func barFollowsTheWindowKeyState() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        let bar = NSProgressIndicator(frame: NSRect(x: 10, y: 30, width: 280, height: 20))
        window.contentView?.addSubview(bar)
        let mirror = InstantProgressBar(source: bar)
        window.contentView?.addSubview(mirror)

        #expect(mirror.fillColor == .tertiaryLabelColor)
        mirror.needsDisplay = false
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(mirror.needsDisplay)
    }

    @Test func leavesProgressBarsInOtherWindowsAlone() throws {
        _ = NSApplication.shared
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        let bar = NSProgressIndicator(frame: NSRect(x: 10, y: 30, width: 280, height: 20))
        bar.isIndeterminate = false
        other.contentView?.addSubview(bar)
        other.orderFront(nil)
        defer { other.orderOut(nil) }
        let host = try Self.hostBundle()
        defer { try? FileManager.default.removeItem(at: host.bundleURL) }
        let driver = UpdateUserDriver(hostBundle: host, delegate: nil)
        defer { driver.dismissUpdateInstallation() }

        driver.showDownloadInitiated(cancellation: {})
        driver.showDownloadDidReceiveExpectedContentLength(100)

        #expect(other.contentView.flatMap(Self.instantBar(in:)) == nil)
        #expect(bar.alphaValue == 1)
    }

    private static func mirror() throws -> InstantProgressBar {
        let mirrors = NSApp.windows.filter { $0.isVisible && UpdateUserDriver.isSparkleStatusWindow($0) }.compactMap { $0.contentView.flatMap(instantBar(in:)) }
        #expect(mirrors.count == 1)
        return try #require(mirrors.first)
    }

    private static func instantBar(in view: NSView) -> InstantProgressBar? {
        if let mirror = view as? InstantProgressBar { return mirror }
        return view.subviews.lazy.compactMap(instantBar(in:)).first
    }

    private static func hostBundle() throws -> Bundle {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("UpdateUserDriverTests-\(UUID().uuidString).app", isDirectory: true)
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": "com.pymodel.verdict.tests",
            "CFBundleName": "Verdict",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "CFBundlePackageType": "APPL",
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        return try #require(Bundle(url: url))
    }
}
