import Foundation

public struct DraftQuestionSet: Equatable, Sendable {
    public enum Selection: String, CaseIterable, Sendable {
        case preset = "Defaults"
        case single = "Single"
        case multiple = "Multiple"
    }

    public static let limit = 8
    public private(set) var selection = Selection.preset
    public var questions: [DraftQuestion] = []

    public init() {}

    public mutating func select(_ selection: Selection) {
        self.selection = selection
        let minimum = selection == .multiple ? 2 : selection == .single ? 1 : 0
        while questions.count < minimum { questions.append(DraftQuestion()) }
    }

    public func resolve(defaults: [DecisionQuestion]) -> [DecisionQuestion]? {
        guard selection != .preset else { return defaults }
        let active = selection == .single ? questions.prefix(1) : questions[...]
        guard ((selection == .single ? 1 : 2)...Self.limit).contains(active.count) else { return nil }
        let resolved = active.enumerated().compactMap { $0.element.resolve(key: "q\($0.offset + 1)") }
        return resolved.count == active.count ? resolved : nil
    }
}

public struct DraftQuestion: Identifiable, Equatable, Sendable {
    public struct Label: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public var text: String
        public init(_ text: String) { self.text = text }
    }

    public static let labelLimit = 10
    public let id = UUID()
    public var prompt = ""
    public var kind = DecisionQuestion.Kind.choice
    public var choices = [Label(""), Label("")]
    public var levels = ["Low", "Moderate", "High"].map(Label.init)

    public init() {}

    func resolve(key: String) -> DecisionQuestion? {
        let title = prompt.trimmed
        guard !title.isEmpty else { return nil }
        var options: [DecisionQuestion.Option] = []
        if kind != .noul {
            let labels = (kind == .score ? levels : choices).map { $0.text.trimmed }
            guard (2...Self.labelLimit).contains(labels.count), labels.allSatisfy({ !$0.isEmpty }),
                  Set(labels.map { $0.lowercased() }).count == labels.count else { return nil }
            options = labels.enumerated().map {
                .init(key: kind == .score ? String($0.offset) : $0.element, title: $0.element, criterion: $0.element)
            }
        }
        return DecisionQuestion(key: key, kind: kind, title: title,
                                instructions: title + DecisionQuestion.antiInjection, options: options)
    }
}
