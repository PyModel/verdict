import AppKit
import Testing
@testable import Verdict

@objc(SUUpdateAlertStandIn)
private final class SparkleAlertStandIn: NSWindowController {}

@MainActor
struct WindowRaiserTests {
    @Test func sparkleWindowsAreRecognisedByTheirController() {
        let sparkle = SparkleAlertStandIn(window: NSWindow())
        #expect(sparkle.window.map(WindowRaiser.isSparkleWindow) == true)

        #expect(!WindowRaiser.isSparkleWindow(NSWindow()))
        let plain = NSWindowController(window: NSWindow())
        #expect(plain.window.map(WindowRaiser.isSparkleWindow) == false)
    }
}
