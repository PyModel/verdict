import Foundation

public struct UpdateConfiguration: Equatable, Sendable {
    public static let feedURL = URL(string: "https://github.com/PyModel/verdict/releases/latest/download/appcast.xml")!

    public let feedURL: URL

    public init?(info: [String: Any]?, bundleURL: URL) {
        guard bundleURL.pathExtension == "app",
              let key = info?["SUPublicEDKey"] as? String, !key.trimmed.isEmpty,
              let feed = (info?["SUFeedURL"] as? String).flatMap(URL.init(string:)),
              feed == Self.feedURL
        else { return nil }
        feedURL = feed
    }
}
