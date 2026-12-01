import Foundation

public enum IssueCategory: Equatable, Sendable {
    case bug
    case crash(CrashReport?)
    case feature

    public var kind: IssueKind {
        switch self {
        case .bug: .bug
        case .crash: .crash
        case .feature: .feature
        }
    }

    public init(kind: IssueKind, crash: CrashReport?) {
        switch kind {
        case .bug: self = .bug
        case .crash: self = .crash(crash)
        case .feature: self = .feature
        }
    }
}

public struct IssueReport: Equatable, Sendable {
    public static let bodyLimit = 6_000
    public static let urlLimit = 7_500
    static let titleLimit = 200
    static let fence = String(repeating: "`", count: 3)

    public var category: IssueCategory
    public var title: String
    public var details: String
    public var diagnostics: String?

    public init(category: IssueCategory, title: String = "", details: String = "", diagnostics: String? = nil) {
        self.category = category
        self.title = title
        self.details = details
        self.diagnostics = diagnostics
    }

    public var kind: IssueKind { category.kind }

    public var fullTitle: String {
        let title = title.trimmed
        return title.hasPrefix(kind.titlePrefix) ? title : kind.titlePrefix + title
    }

    public var body: String {
        body(limit: Self.bodyLimit)
    }

    public func body(limit: Int) -> String {
        var description = details.trimmed.isEmpty ? "_No description._" : details.trimmed
        var sections: [String] = []
        switch category {
        case .crash(let crash?):
            sections.append("### Crash\n\n\(Self.block(crash.summary))")
        case .bug, .feature, .crash(nil):
            break
        }
        if let diagnostics {
            sections.append("### Environment\n\n\(Self.block(diagnostics))")
        }
        let fixedLength = sections.reduce("### Description\n\n".count) { $0 + $1.count + 2 }
        let shortened = "\n\n_Description shortened to fit._"
        if fixedLength + description.count > limit, limit - fixedLength > shortened.count + 200 {
            description = String(description.prefix(limit - fixedLength - shortened.count)) + shortened
        }
        sections.insert("### Description\n\n\(description)", at: 0)
        let body = sections.joined(separator: "\n\n")
        guard body.count > limit else { return body }
        let kept = String(body.prefix(max(0, limit - 40)))
        let insideBlock = kept.components(separatedBy: Self.fence).count % 2 == 0
        return kept + (insideBlock ? "\n\(Self.fence)" : "") + "\n\n_Report shortened to fit._"
    }

    public func newIssueURL(repository: URL) -> URL {
        let base = repository.appending(path: "issues/new")
        var limit = Self.bodyLimit
        var titleLimit = Self.titleLimit
        while true {
            let url = Self.url(base, title: String(fullTitle.prefix(titleLimit)), body: body(limit: limit))
            if url.absoluteString.utf8.count <= Self.urlLimit || (limit <= 0 && titleLimit <= 0) { return url }
            if limit > 0 {
                limit = limit > 400 ? limit * 3 / 4 : 0
            } else {
                titleLimit = titleLimit > 8 ? titleLimit / 2 : 0
            }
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
