import Foundation

public struct IssueReport: Equatable, Sendable {
    public static let bodyLimit = 6_000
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
        let description = details.trimmed.isEmpty ? "_No description._" : details.trimmed
        var sections = ["### Description\n\n\(description)"]
        if kind == .crash, let crash {
            sections.append("### Crash\n\n\(Self.block(crash.summary))")
        }
        if let diagnostics {
            sections.append("### Environment\n\n\(Self.block(diagnostics))")
        }
        let body = sections.joined(separator: "\n\n")
        guard body.count > Self.bodyLimit else { return body }
        let kept = String(body.prefix(Self.bodyLimit - 40))
        let insideBlock = kept.components(separatedBy: Self.fence).count % 2 == 0
        return kept + (insideBlock ? "\n\(Self.fence)" : "") + "\n\n_Report shortened to fit._"
    }

    public func newIssueURL(repository: URL) -> URL {
        let base = repository.appending(path: "issues/new")
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "title", value: fullTitle),
            URLQueryItem(name: "body", value: body),
        ]
        return components?.url ?? base
    }

    private static func block(_ text: String) -> String {
        "\(fence)\n\(text)\n\(fence)"
    }
}
