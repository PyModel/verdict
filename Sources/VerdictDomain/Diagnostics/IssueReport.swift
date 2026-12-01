import Foundation

public struct IssueReport: Equatable, Sendable {
    public static let bodyLimit = 6_000
    public static let urlLimit = 7_500
    static let titleLimit = 200
    static let fence = String(repeating: "`", count: 3)

    public var kind: IssueKind
    public var title: String
    public var details: String
    public var diagnostics: String?
    public var crash: CrashReport?

    public init(kind: IssueKind, title: String = "", details: String = "", diagnostics: String? = nil, crash: CrashReport? = nil) {
        self.kind = kind
        self.title = title
        self.details = details
        self.diagnostics = diagnostics
        self.crash = crash
    }

    public var fullTitle: String {
        let title = title.trimmed
        return title.hasPrefix(kind.titlePrefix) ? title : kind.titlePrefix + title
    }

    public var body: String {
        body(limit: Self.bodyLimit)
    }

    public func body(limit: Int) -> String {
        let description = details.trimmed.isEmpty ? "_No description._" : details.trimmed
        var sections = ["### Description\n\n\(description)"]
        if kind == .crash, let crash {
            sections.append("### Crash\n\n\(Self.block(crash.summary))")
        }
        if let diagnostics {
            sections.append("### Environment\n\n\(Self.block(diagnostics))")
        }
        let body = sections.joined(separator: "\n\n")
        guard body.count > limit else { return body }
        let kept = String(body.prefix(max(0, limit - 40)))
        let insideBlock = kept.components(separatedBy: Self.fence).count % 2 == 0
        return kept + (insideBlock ? "\n\(Self.fence)" : "") + "\n\n_Report shortened to fit._"
    }

    public func newIssueURL(repository: URL) -> URL {
        let base = repository.appending(path: "issues/new")
        var limit = Self.bodyLimit
        while true {
            let url = Self.url(base, title: String(fullTitle.prefix(Self.titleLimit)), body: body(limit: limit))
            if url.absoluteString.utf8.count <= Self.urlLimit || limit <= 0 { return url }
            limit = limit > 400 ? limit * 3 / 4 : 0
        }
    }

    private static func url(_ base: URL, title: String, body: String) -> URL {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
        components?.percentEncodedQuery = "title=\(encode(title))&body=\(encode(body))"
        return components?.url ?? base
    }

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: queryValueCharacters) ?? ""
    }

    private static let queryValueCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func block(_ text: String) -> String {
        "\(fence)\n\(text)\n\(fence)"
    }
}
