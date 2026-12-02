import Foundation

enum AppBuild {
    static let repositoryURL = URL(string: "https://github.com/PyModel/verdict")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    }

    static var build: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    static var versionNumber: String {
        build.map { "\(version) (\($0))" } ?? version
    }

    static var versionLine: String {
        "Version \(versionNumber)"
    }

    static var copyright: String? {
        Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
    }
}
