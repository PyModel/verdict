import Foundation
import Testing
@testable import VerdictCore

@Suite struct UpdateConfigurationTests {
    private static let app = URL(filePath: "/Applications/Verdict.app")
    private static let feed = "https://verdict.pymodel.com/appcast.xml"

    @Test func aSignedReleaseBuildChecksTheVerdictFeed() {
        let configuration = UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": Self.feed], bundleURL: Self.app)
        #expect(configuration?.feedURL == UpdateConfiguration.feedURL)
    }

    @Test func buildsWithoutAKeyOrOutsideAnAppBundleDoNotUpdate() {
        #expect(UpdateConfiguration(info: ["SUFeedURL": Self.feed], bundleURL: Self.app) == nil)
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": " ", "SUFeedURL": Self.feed], bundleURL: Self.app) == nil)
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": Self.feed], bundleURL: URL(filePath: "/tmp/Verdict")) == nil)
        #expect(UpdateConfiguration(info: nil, bundleURL: Self.app) == nil)
    }

    @Test func anyOtherFeedIsRefused() {
        for feed in ["http://verdict.pymodel.com/appcast.xml",
                     "https://verdict.pymodel.com.evil.example/appcast.xml",
                     "https://github.com/PyModel/verdict/releases/latest/download/appcast.xml",
                     "https://evil.example/PyModel/verdict/releases/latest/download/appcast.xml",
                     "https://github.com/someone/verdict/releases/latest/download/appcast.xml"] {
            #expect(UpdateConfiguration(info: ["SUPublicEDKey": "key", "SUFeedURL": feed], bundleURL: Self.app) == nil, "\(feed)")
        }
    }
}
