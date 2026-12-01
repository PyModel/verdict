import Foundation

public struct AppRelease: Equatable, Sendable {
    public let version: String
    public let pageURL: URL
    public let downloadURL: URL?

    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = components(candidate)
        let rhs = components(current)
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    private static func components(_ version: String) -> [Int] {
        let core = version.trimmed.drop { $0 == "v" }.split(separator: "-").first ?? ""
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }
}
