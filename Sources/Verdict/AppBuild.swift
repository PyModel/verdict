import Foundation

enum AppBuild {
    static let repositoryURL = URL(string: "https://github.com/PyModel/verdict")!
    static let newIssueURL = URL(string: "https://github.com/PyModel/verdict/issues/new")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    }

    static var build: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    static var versionLine: String {
        build.map { "Version \(version) (\($0))" } ?? "Version \(version)"
    }

    static var copyright: String? {
        Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
    }
}
