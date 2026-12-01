import Foundation

public struct UpdateChecker: Sendable {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/PyModel/verdict/releases/latest")!

    private let session: URLSession
    private let endpoint: URL

    public init(session: URLSession = .shared, endpoint: URL = latestReleaseURL) {
        self.session = session
        self.endpoint = endpoint
    }

    public func check(currentVersion: String) async throws -> UpdateCheck {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UpdateCheckError.badResponse }
        if http.statusCode == 404 { return .noReleases }
        guard http.statusCode == 200 else { throw UpdateCheckError.status(http.statusCode) }
        let release = try Self.release(from: data)
        guard AppRelease.isVersion(release.version, newerThan: currentVersion) else {
            return .upToDate(latest: release.version)
        }
        return .available(release)
    }

    static func release(from data: Data) throws -> AppRelease {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let page = URL(string: payload.htmlURL), Self.isGitHub(page)
        else { throw UpdateCheckError.badResponse }
        let download = payload.assets
            .compactMap { URL(string: $0.browserDownloadURL) }
            .first { $0.pathExtension == "dmg" && Self.isGitHub($0) }
        let version = payload.tagName.trimmed.drop { $0 == "v" }
        guard !version.isEmpty else { throw UpdateCheckError.badResponse }
        return AppRelease(version: String(version), pageURL: page, downloadURL: download)
    }

    private static func isGitHub(_ url: URL) -> Bool {
        url.scheme == "https" && url.host() == "github.com"
    }

    private struct Payload: Decodable {
        struct Asset: Decodable {
            let browserDownloadURL: String

            enum CodingKeys: String, CodingKey {
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let htmlURL: String
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case assets
        }
    }
}
